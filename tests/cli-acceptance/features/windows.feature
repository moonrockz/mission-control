Feature: The kb commands on Windows
  The kb commands read each path of the machine in the form of the system of the run. A
  path of Windows can have a drive, `\` or `/`, and double quotes; the command refuses a
  path that it cannot read and names the reason. A message and the text output name a
  path in the form of the system, and a JSONL record names it with `/` on each system.

  # Paths of targets on Windows

  Scenario: Absolute drive path
    Given the command runs on Windows in "C:\code"
    And the bundle "C:\Users\ana\kb" has the concept "bad.md" without a type
    When I run "mission-control kb validate C:\Users\ana\kb --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  Scenario: Relative path with backslash
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "decisions/0001.md" without a type
    When I run "mission-control kb validate docs\decisions\0001.md --format jsonl"
    Then the exit code is 1
    And the findings include "error concept-missing-type /decisions/0001.md"
    And standard output mentions "\"bundle\":\"docs\",\"path\":\"/decisions/0001.md\""

  Scenario: Path in double quotes
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate \"C:\code\docs\" --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  Scenario: Root without a drive
    Given the command runs on Windows in "D:\work"
    And the bundle "D:\code\docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate \code\docs --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"
    And standard output mentions "\"bundle\":\"D/code/docs\""

  # Path forms that the command refuses

  Scenario: Path relative to the current folder of a drive
    Given the command runs on Windows in "C:\code"
    When I run "mission-control kb validate C:acme_retail"
    Then the exit code is 2
    And standard error mentions "'C:acme_retail'"
    And standard error mentions "Windows reads it from the current folder of drive C:"

  Scenario: Network path
    Given the command runs on Windows in "C:\code"
    When I run "mission-control kb validate \\fileserver\team\kb"
    Then the exit code is 2
    And standard error mentions "the kb commands do not read a network path yet: '\\fileserver\team\kb'"
    And standard error mentions "Map the share to a drive letter"

  Scenario: Name of only dots on Windows
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate docs\..."
    Then the exit code is 2
    And standard error mentions "'docs\...' is not a path of a file or a folder."

  Scenario: Device name on Windows
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate NUL"
    Then the exit code is 2
    And standard error mentions "'NUL' is not a path of a file or a folder."

  Scenario: Stream name on Windows
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate docs\bad.md::$DATA"
    Then the exit code is 2
    And standard error mentions "'docs\bad.md::$DATA' is not a path of a file or a folder."
    And the command reads the content of the Windows file "C:\code\docs\bad.md" 0 times

  Scenario: Device name on Linux
    Given the command runs on Linux in "/code"
    And the bundle "nul" has the concept "bad.md" without a type
    When I run "mission-control kb validate nul --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  # Working folder on a network path

  Scenario: Shell in a share
    Given the command runs on Windows in "\\fileserver\team\kb"
    When I run "mission-control kb validate"
    Then the exit code is 1
    And standard error mentions "the kb commands do not read a network path yet: '\\fileserver\team\kb'"
    And standard error mentions "Map the share to a drive letter"

  # Backslash in a name on Linux and macOS

  Scenario: Name with a backslash
    Given the bundle "notes/old" has the concept "bad.md" without a type
    When I run "mission-control kb validate notes\old"
    Then the exit code is 2
    And standard error mentions "notes\old"
    And standard error mentions "which the kb commands cannot read"
    And the command reads no content of the file "/w/notes/old/index.md"

  # Backslash in a path of a project file

  Scenario: Extension file with a backslash on Linux
    Given the command runs on Linux in "/code"
    And the project declares the extension "team-checks" with the file "extensions\team_checks.wasm"
    And the module file "extensions/team_checks.wasm" of the extension
    And the rule pack "rules/notes.yaml" of the example
    And the bundle "docs"
    And the release note "1.4" of the bundle "docs" starts with "PAY-1042"
    When I run "mission-control kb validate docs --format jsonl"
    Then the command reads the content of the file "/code/extensions/team_checks.wasm" 1 times
    And the report has 0 findings of the rule "extension-unavailable"
    And the report has 1 findings of the rule "release-note-fix-has-ticket"

  Scenario: Extension file with a backslash on Windows
    Given the command runs on Windows in "C:\code"
    And the project declares the extension "team-checks" with the file "extensions\team_checks.wasm"
    And the module file "extensions/team_checks.wasm" of the extension
    And the rule pack "rules/notes.yaml" of the example
    And the bundle "docs"
    And the release note "1.4" of the bundle "docs" starts with "PAY-1042"
    When I run "mission-control kb validate docs --format jsonl"
    Then the command reads the content of the Windows file "C:\code\extensions\team_checks.wasm" 1 times
    And the report has 0 findings of the rule "extension-unavailable"
    And the report has 1 findings of the rule "release-note-fix-has-ticket"

  # Bundles below a folder whose name starts with a dot

  Scenario: Worktree in a dot folder
    Given the command runs on Linux in "/home/ana/.t3/worktrees/repo"
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate docs --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"
    And standard error does not mention "no OKF bundle is at or above"

  Scenario: Dot folder below the search
    Given the command runs on Linux in "/home/ana/repo"
    And the bundle ".cache/kb" has the concept "bad.md" without a type
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate --format jsonl"
    Then the report has 1 findings of the rule "concept-missing-type"
    And standard output mentions "\"bundle\":\"docs\""
    And standard output does not mention ".cache"

  # Label of a bundle outside the working folder on Windows

  Scenario: Bundle on another drive
    Given the command runs on Windows in "C:\code"
    And the bundle "D:\kb" has the concept "a.md" without a type
    When I run "mission-control kb validate D:\kb --format jsonl"
    Then the exit code is 1
    And standard output mentions "\"bundle\":\"D/kb\",\"path\":\"/a.md\""

  Scenario: Label read back
    Given the command runs on Windows in "C:\code"
    And the bundle "D:\kb" has the concept "a.md" without a type
    And the bundle "D:\kb" has the concept "b.md" without a type
    And standard input:
      """
      {"v":"0.1.0","finding":{"severity":"error","rule":"concept-missing-type","subject":"document","bundle":"D/kb","path":"/a.md","line":2,"message":"the concept has no `type`"}}
      """
    When I run "mission-control kb validate --stdin --format jsonl"
    Then the exit code is 1
    And the findings include "error concept-missing-type /a.md"
    And the findings do not include "error concept-missing-type /b.md"

  # One folder with two spellings on Windows

  Scenario: Two spellings of one bundle
    Given the command runs on Windows in "C:\code"
    And the folders of the machine ignore the case of letters
    And the bundle "docs" has the concept "bad.md" without a type
    When I run "mission-control kb validate C:\Code\Docs c:\code\docs --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  Scenario: Two spellings in two file targets
    Given the command runs on Windows in "C:\code"
    And the folders of the machine ignore the case of letters
    And the bundle "b" has the concept "bad.md" without a type
    And the file "b/other.md":
      """
      ---
      type: Note
      ---
      """
    When I run "mission-control kb validate B\other.md b\bad.md --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  Scenario: Two spellings of one pack in kb.use
    Given the command runs on Windows in "C:\code"
    And the folders of the machine ignore the case of letters
    And the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml", "RULES/Notes.yaml"]
      """
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      """
    And the bundle "docs"
    When I run "mission-control kb validate docs --format jsonl"
    Then the exit code is 0
    And the report has 0 findings of the rule "rule-override-refused"

  Scenario: Name with a dot at the end
    Given the command runs on Windows in "C:\code"
    And the bundle "b" has the concept "bad.md" without a type
    When I run "mission-control kb validate b b. --format jsonl"
    Then the exit code is 1
    And the report has 1 findings of the rule "concept-missing-type"

  # Entry that the command cannot read

  Scenario: Locked entry in a bundle
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "bad.md" without a type
    And the entry "C:\code\docs\locked.md" cannot be read
    When I run "mission-control kb validate docs"
    Then the exit code is 1
    And standard error mentions "cannot read 'docs\locked.md': Access is denied."
    And standard error does not mention "does not exist"

  # Paths in the messages and the text output

  Scenario: Finding in the text form on Windows
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "decisions/0001.md" without a type
    When I run "mission-control kb validate docs"
    Then the exit code is 1
    And standard output has a line that starts with "docs\decisions\0001.md:2:"

  Scenario: Missing bundle on Windows
    Given the command runs on Windows in "C:\code"
    And the absolute file "C:\Users\ana\empty\readme.txt":
      """
      No bundle.
      """
    When I run "mission-control kb validate C:\Users\ana\empty"
    Then the exit code is 2
    And standard error mentions "no OKF bundle is at or above 'C:\Users\ana\empty'"

  Scenario: Path longer than the limit of Windows
    Given the command runs on Windows in "C:\code"
    And the bundle "folder-of-the-limit-00\folder-of-the-limit-01\folder-of-the-limit-02\folder-of-the-limit-03\folder-of-the-limit-04\folder-of-the-limit-05\folder-of-the-limit-06\folder-of-the-limit-07\folder-of-the-limit-08\folder-of-the-limit-09\folder-of-the-limit-10\folder-of-the-limit-11\folder-of-the-limit-12" has the concept "bad.md" without a type
    When I run "mission-control kb validate C:\code\folder-of-the-limit-00\folder-of-the-limit-01\folder-of-the-limit-02\folder-of-the-limit-03\folder-of-the-limit-04\folder-of-the-limit-05\folder-of-the-limit-06\folder-of-the-limit-07\folder-of-the-limit-08\folder-of-the-limit-09\folder-of-the-limit-10\folder-of-the-limit-11\folder-of-the-limit-12"
    Then the exit code is 2
    And standard error mentions "folder-of-the-limit-12"
    And standard error mentions "260"
    And standard error does not mention "does not exist"

  Scenario: Missing bundle on Linux
    Given the command runs on Linux in "/home/ana"
    And the absolute file "/srv/empty/readme.txt":
      """
      No bundle.
      """
    When I run "mission-control kb validate /srv/empty"
    Then the exit code is 2
    And standard error mentions "no OKF bundle is at or above '/srv/empty'"

  # Paths in the JSONL records of the knowledge commands

  Scenario: Same records on Windows and Linux
    Given the command runs on Windows in "C:\code"
    And the bundle "docs" has the concept "decisions/0001.md" without a type
    When I run "mission-control kb validate docs --format jsonl"
    And the command runs on Linux in "/code"
    And I run "mission-control kb validate docs --format jsonl"
    Then the two runs write the same standard output

  Scenario: Absent extension file on Windows
    Given the command runs on Windows in "C:\code"
    And the project declares the extension "team-checks" with the file "extensions/absent.wasm"
    And the rule pack "rules/notes.yaml" of the example
    And the bundle "docs"
    And the release note "1.4" of the bundle "docs" starts with "PAY-1042"
    When I run "mission-control kb validate docs --format jsonl"
    And the command runs on Linux in "/code"
    And I run "mission-control kb validate docs --format jsonl"
    Then the report has 1 findings of the rule "extension-unavailable"
    And standard output mentions "extensions/absent.wasm"
    And the "finding" records of the two runs are equal

  Scenario: Extension file outside the project on Windows
    Given the command runs on Windows in "C:\code"
    And the project declares the extension "team-checks" with the file "../other/team_checks.wasm"
    And the rule pack "rules/notes.yaml" of the example
    And the bundle "docs"
    And the release note "1.4" of the bundle "docs" starts with "PAY-1042"
    When I run "mission-control kb validate docs --format jsonl"
    And the command runs on Linux in "/code"
    And I run "mission-control kb validate docs --format jsonl"
    Then the report has 1 findings of the rule "extension-unavailable"
    And standard output mentions "`../other/team_checks.wasm` is outside the project folder `.`"
    And the "finding" records of the two runs are equal

  Scenario: Setting that is not a setting on Windows
    Given the command runs on Windows in "C:\code"
    And the file "mission-control.toml":
      """
      [kb]
      bogus = 1
      """
    And the bundle "docs"
    When I run "mission-control kb validate docs --format jsonl"
    Then standard output mentions "\"message\":\"mission-control.toml: `kb.bogus` is not a setting\""
    And standard output does not mention "C:/"

  Scenario: Setting that is not a setting in the text form on Windows
    Given the command runs on Windows in "C:\code"
    And the file "mission-control.toml":
      """
      [kb]
      bogus = 1
      """
    And the bundle "docs"
    When I run "mission-control kb validate docs"
    Then standard output mentions "mission-control.toml: `kb.bogus` is not a setting"
    And standard output does not mention "C:/"
    And standard error does not mention "C:/"

  # Rule commands on Windows

  Scenario: Pack path with backslash
    Given the command runs on Windows in "C:\code"
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      """
    When I run "mission-control kb rules check rules\notes.yaml"
    Then the exit code is 0

  Scenario: Fixture of a pack on Windows
    Given the command runs on Windows in "C:\code"
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/open-ticket
          expect:
            - { rule: note-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/open-ticket/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/open-ticket/a.md":
      """
      ---
      type: Note
      ---
      """
    When I run "mission-control kb rules test rules\notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules\notes.yaml fixtures\open-ticket"

  Scenario: Extension of a test case on Windows
    Given the command runs on Windows in "C:\code"
    And the project declares the extension "team-checks" with the file "extensions/team_checks.wasm"
    And the module file "extensions/team_checks.wasm" of the extension
    And the pack "rules/notes.yaml" of the example has 1 test cases of the fixture "fixtures/closed-ticket"
    And the bundle "rules/fixtures/closed-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/closed-ticket/notes" starts with "PAY-2000"
    When I run "mission-control kb rules test rules\notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules\notes.yaml fixtures\closed-ticket"
    And the command reads the content of the Windows file "C:\code\extensions\team_checks.wasm" 1 times

  # Backslash in the paths of packs and fixtures on Linux and macOS

  Scenario: Pack and fixture with a backslash on Linux
    Given the command runs on Linux in "/code"
    And the file "mission-control.toml":
      """
      [kb]
      use = ['rules\notes.yaml']
      """
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures\open-ticket
          expect:
            - { rule: note-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/open-ticket/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/open-ticket/a.md":
      """
      ---
      type: Note
      ---
      """
    When I run "mission-control kb rules test"
    Then the exit code is 0
    And standard output has the line "pass rules/notes.yaml fixtures/open-ticket"

  # Paths in the output of the rule commands

  Scenario: Rule list on Windows
    Given the command runs on Windows in "C:\code"
    And the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]
      """
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      """
    And the bundle "docs"
    When I run "mission-control kb rules list"
    And I run "mission-control kb rules list --format jsonl"
    Then standard output mentions "\"source\":\"rules/notes.yaml\""
    And the previous run has the line "note-needs-owner  error  rules\notes.yaml  (default)"

  Scenario: Test result on Windows
    Given the command runs on Windows in "C:\code"
    And the file "rules/notes.yaml":
      """
      pack: notes
      rules:
        - name: note-needs-owner
          severity: error
          select: { type: Note }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/open-ticket
          expect:
            - { rule: note-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/open-ticket/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/open-ticket/a.md":
      """
      ---
      type: Note
      ---
      """
    When I run "mission-control kb rules test rules\notes.yaml --format jsonl"
    Then the exit code is 0
    And standard output mentions "\"pack\":\"rules/notes.yaml\""
    And standard output mentions "\"fixture\":\"fixtures/open-ticket\""
