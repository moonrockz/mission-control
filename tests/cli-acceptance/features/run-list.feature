Feature: Run list command
  Users, scripts and agents list the runs of a project from the command line,
  with the same values that Home shows, in text or JSONL format.

  Scenario: Runs of the current project
    Given the time is "2026-12-09T10:00:00Z"
    And the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"add-factory-situation-ledger","kind":"Change","changes":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"1796716800000","health":"Stuck"},
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"1796810040000","health":"OffPlan","pull_request":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121","head_branch":"campaign/extensions-wave-a"}}
      ]}}
      """
    When I run "mission-control run list"
    Then the exit code is 0
    And line 1 of standard output is "HEALTH    KIND      RUN                           BRANCH                      TASKS  SIZE AFTER DELIVERY   IDLE  PULL REQUEST  PARKED"
    And line 2 of standard output is "Off plan  Campaign  extensions-wave-a             campaign/extensions-wave-a  7/128  237 lines, 6 commits  6m    #121 draft    -"
    And line 3 of standard output is "Stuck     Change    add-factory-situation-ledger  -                           13/13  -                     1d    -             -"

  Scenario: Parked run
    Given the time is "2026-12-09T10:00:00Z"
    And the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"runs":[
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"1796810040000","health":"OffPlan","pull_request":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121","head_branch":"campaign/extensions-wave-a"}}
      ],"parked":[
        {"branch":"feat/old","last_commit_at":"1795773600000","reason":{"Merged":96}},
        {"change":"add-docx-format-adapter","last_commit_at":"1795600800000","reason":"Idle"}
      ]}}
      """
    When I run "mission-control run list"
    Then the exit code is 0
    And line 1 of standard output is "HEALTH    KIND      RUN                      BRANCH                      TASKS  SIZE AFTER DELIVERY   IDLE  PULL REQUEST  PARKED"
    And line 2 of standard output is "Off plan  Campaign  extensions-wave-a        campaign/extensions-wave-a  7/128  237 lines, 6 commits  6m    #121 draft    -"
    And line 3 of standard output is "-         -         feat/old                 feat/old                    -      -                     12d   -             merged #96"
    And line 4 of standard output is "-         -         add-docx-format-adapter  -                           -      -                     14d   -             idle"

  Scenario: Unknown project
    When I run "mission-control run list payments"
    Then the exit code is 1
    And standard error mentions "no project matches 'payments'"
    And standard output is empty

  Scenario: JSONL record
    Given the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"TipCommit","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[{"change":"add-a","ticked":4,"total":100}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"1796810040000","health":"OffPlan","pull_request":{"number":121,"title":"Extensions wave A","draft":false,"url":"https://github.com/acme/payments/pull/121","head_branch":"campaign/extensions-wave-a"}}
      ]}}
      """
    When I run "mission-control run list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "delivery.run" records
    And each line has the key v and one record key
    And standard output mentions "\"project\":\"urn:mc:proj:"
    And standard output mentions "\"name\":\"extensions-wave-a\",\"kind\":\"Campaign\",\"health\":\"OffPlan\",\"branch\":\"campaign/extensions-wave-a\""
    And standard output mentions "\"tasks\":[{\"change\":\"add-a\",\"ticked\":4,\"total\":100}]"
    And standard output mentions "\"commits_after_delivery\":6,\"requirement_lines_after_delivery\":237"
    And standard output mentions "\"last_commit_at\":\"2026-12-09T09:54:00.000Z\""
    And standard output mentions "\"pull_request\":{\"Open\":{\"number\":121,\"title\":\"Extensions wave A\",\"draft\":false,\"url\":\"https://github.com/acme/payments/pull/121\"}}"
    And standard output does not mention "head_branch"
    And standard output does not mention "\"state\""

  Scenario: JSONL parked record
    Given the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"runs":[
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[],"size":{"commits":1,"requirement_lines":0,"delivery_lines":5,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"1796810040000","health":"OnPlan"}
      ],"parked":[
        {"branch":"feat/old","last_commit_at":"1795773600000","reason":{"Merged":96}},
        {"change":"add-docx-format-adapter","last_commit_at":"1795600800000","reason":"Idle"}
      ]}}
      """
    When I run "mission-control run list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "delivery.run" records
    And standard output has 2 "delivery.parked_run" records
    And each line has the key v and one record key
    And the "delivery.parked_run" records have the version "0.1.0"
    And standard output mentions "\"delivery.parked_run\":{\"project\":\"urn:mc:proj:"
    And standard output mentions "\"name\":\"feat/old\",\"branch\":\"feat/old\",\"last_commit_at\":\"2026-11-27T10:00:00.000Z\",\"reason\":{\"Merged\":96}}"
    And standard output does not mention "merged_pull_request"
    And standard output mentions "\"name\":\"add-docx-format-adapter\",\"last_commit_at\":\"2026-11-25T10:00:00.000Z\",\"reason\":\"Idle\"}"
    And standard output does not mention "head_branch"
    And standard output does not mention "\"state\""

  Scenario: JSONL record with no open pull request
    Given the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[],"size":{"commits":1,"requirement_lines":0,"delivery_lines":5,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"1796810040000","health":"OnPlan"}
      ]}}
      """
    When I run "mission-control run list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "delivery.run" records
    And standard output mentions "\"kind\":\"Campaign\",\"health\":\"OnPlan\""
    And standard output mentions "\"pull_request\":\"NotOpen\""
    And standard output does not mention "head_branch"
    And standard output does not mention "\"state\""

  Scenario: JSONL record with unknown pull requests
    Given the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Unknown":"gh is not installed"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"add-factory-situation-ledger","kind":"Change","changes":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"1796716800000","health":"Stuck"}
      ]}}
      """
    When I run "mission-control run list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "delivery.run" records
    And standard output mentions "\"kind\":\"Change\",\"health\":\"Stuck\""
    And standard output mentions "\"pull_request\":{\"Unknown\":\"gh is not installed\"}"
    And standard output does not mention "head_branch"
    And standard output does not mention "\"state\""

  Scenario: Three runs in JSONL
    Given the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Known":"GhCli"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"add-factory-situation-ledger","kind":"Change","changes":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"1796716800000","health":"Stuck"},
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[],"size":{"commits":1,"requirement_lines":0,"delivery_lines":5,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"1796810040000","health":"OnPlan"},
        {"name":"spike/idea","kind":"Spike","branch":"spike/idea","changes":[],"size":{"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"1796716800000","health":"Idle"}
      ]}}
      """
    When I run "mission-control run list --format jsonl"
    Then the exit code is 0
    And standard output has 3 "delivery.run" records
    And each line has the key v and one record key
    And the "delivery.run" records have the version "0.1.0"

  Scenario: Not a repository
    Given the server gives the runs:
      """
      {"Unavailable":"/w is not a Git repository"}
      """
    When I run "mission-control run list"
    Then the exit code is 1
    And standard error mentions "/w is not a Git repository"
    And standard output is empty

  Scenario: No gh
    Given the time is "2026-12-09T10:00:00Z"
    And the server gives the runs:
      """
      {"Available":{"base":"origin/main","base_updated_at":"1796805000000","base_time_source":"Reflog","pull_requests":{"Unknown":"gh is not installed"},"open_pull_requests":[],"recent_merges":[],"parked":[],"runs":[
        {"name":"extensions-wave-a","kind":"Campaign","branch":"campaign/extensions-wave-a","changes":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"1796810040000","health":"OffPlan"}
      ]}}
      """
    When I run "mission-control run list"
    Then the exit code is 0
    And line 2 of standard output is "Off plan  Campaign  extensions-wave-a  campaign/extensions-wave-a  7/128  237 lines, 6 commits  6m    unknown       -"
    And standard error mentions "gh is not installed"
