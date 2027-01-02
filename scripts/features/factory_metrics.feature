Feature: Software factory metrics
  The metrics script parses its arguments, reads the CI workflow runs, jobs and pull requests
  from GitHub, and reports measurements for a window of days.

  # --- Usage errors (Task 2.1) ---

  Scenario: Unknown argument
    When the caller passes the arguments "--verbose"
    Then the exit code is 2
    And standard error has the usage

  Scenario Outline: Number of days out of range
    When the caller passes the arguments "--days <value>"
    Then the exit code is 2
    And standard error has the usage

    Examples:
      | value |
      | 0     |
      | 91    |
      | week  |

  # --- Repository URL parsing (Task 2.2 / 3.1) ---

  Scenario Outline: Valid GitHub origin URL
    When the script parses the origin URL "<url>"
    Then the exit code is 0
    And the repository name is "moonrockz/mission-control"

    Examples:
      | url                                              |
      | https://github.com/moonrockz/mission-control.git |
      | https://github.com/moonrockz/mission-control     |
      | git@github.com:moonrockz/mission-control.git     |
      | git@github.com:moonrockz/mission-control         |

  Scenario Outline: Unsupported origin URL
    When the script parses the origin URL "<url>"
    Then the exit code is 1
    And standard output is empty
    And standard error contains "github.com"

    Examples:
      | url                                             |
      | https://gitlab.com/moonrockz/mission-control.git |
      | git@example.com:moonrockz/mission-control.git   |

  # --- Strict JSON parsing (Task 2.2) ---

  Scenario: Missing field in runs JSON names the field
    When the script parses a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 100,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-07T10:00:00Z",
            "updated_at": "2026-12-07T10:05:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    Then the exit code is 1
    And standard error contains "run_started_at"

  Scenario: Invalid timestamp in jobs JSON names the field
    When the script parses a jobs page JSON:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 200,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-07 10:00:00",
            "started_at": "2026-12-07T10:00:02Z",
            "completed_at": "2026-12-07T10:01:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    Then the exit code is 1
    And standard error contains "created_at"

  Scenario: Negative runner_id in jobs JSON names the field
    When the script parses a jobs page JSON:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 201,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-07T10:00:00Z",
            "started_at": "2026-12-07T10:00:02Z",
            "completed_at": "2026-12-07T10:01:00Z",
            "runner_id": -5,
            "labels": ["ubuntu-latest"],
            "steps": []
          }
        ]
      }
      """
    Then the exit code is 1
    And standard error contains "runner_id"

  Scenario: Missing timeline filteredCount in pull requests JSON names the field
    When the script parses an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 10,
                  "createdAt": "2026-12-07T09:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/x",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    Then the exit code is 1
    And standard error contains "filteredCount"

  # --- Window and completeness (Task 2.3) ---

  Scenario: Default window
    Given the script starts at "2026-12-07T19:10:00.400Z"
    Then the window has from "2026-11-23T19:10:00Z", last "2026-12-07T19:09:59Z" and to_exclusive "2026-12-07T19:10:00Z"

  Scenario: Selected window
    Given the script starts at "2026-12-07T19:10:00.400Z"
    When the caller passes the arguments "--days 7"
    Then the exit code is 0
    And the window has from "2026-11-30T19:10:00Z", last "2026-12-07T19:09:59Z" and to_exclusive "2026-12-07T19:10:00Z"

  Scenario: Run in the second of the start is excluded from the window
    Given the script starts at "2026-12-07T18:35:58.200Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 9001,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-07T18:35:58Z",
            "run_started_at": "2026-12-07T18:35:58Z",
            "updated_at": "2026-12-07T18:36:10Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.total" is 0

  Scenario: Run made after the start of the script is excluded
    Given the script starts at "2026-12-07T18:35:58.200Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 9002,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-07T18:35:59Z",
            "run_started_at": "2026-12-07T18:35:59Z",
            "updated_at": "2026-12-07T18:36:10Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.total" is 0

  Scenario Outline: Window with more than 1000 runs stops and tells caller to select fewer days
    Given a runs page JSON:
      """json
      {
        "total_count": <total>,
        "workflow_runs": []
      }
      """
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "fewer days"

    Examples:
      | total |
      | 1400  |
      | 2500  |

  Scenario: Two pages of 158 distinct runs
    Given 2 runs pages with total 158 and 158 distinct runs in the window
    When the script measures the data
    Then the exit code is 0
    And the count "runs.total" is 158

  Scenario: Window with 1000 distinct runs across ten pages
    Given 10 runs pages with total 1000 and 1000 distinct runs in the window
    When the script measures the data
    Then the exit code is 0
    And the count "runs.total" is 1000

  Scenario: Later page without rows gives no report
    Given a first runs page with total 158 and 100 runs and a second page with total 0 and no runs
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "Start the script again"

  Scenario: Same run on two pages gives no report
    Given two runs pages with total 158 and one duplicate run
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "Start the script again"

  Scenario: Draft on the second page of open pull requests
    Given two open pull requests pages with 130 open pull requests and 1 draft on the second page
    When the script measures the data
    Then the exit code is 0
    And the count "open_pull_requests.total" is 130
    And the count "open_pull_requests.draft" is 1

  Scenario: Only macOS job on the second page of jobs
    Given a run 500 with 100 linux jobs on page 1 and 1 macOS job waiting 42 seconds on page 2
    When the script measures the data
    Then the exit code is 0
    And the group "job_wait.macos" has count 1, median 42, p90 42 and max 42
    And the count "jobs.total" is 101

  Scenario: Pull requests on three pages match a run on page 3
    Given three pages of 230 pull requests where PR 15 on page 3 has branch "feat/old"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 501,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-07T15:00:00Z",
            "run_started_at": "2026-12-07T15:00:00Z",
            "updated_at": "2026-12-07T15:05:00Z",
            "head_branch": "feat/old",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "runs_per_pull_request" has count 1, median 1, p90 1 and max 1
    And the count "runs_without_pull_request" is 0

  Scenario: Pull request that changes between two pages still gets its run
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 3,
              "pageInfo": { "hasNextPage": true, "endCursor": "c1" },
              "nodes": [
                {
                  "number": 30,
                  "createdAt": "2026-12-07T10:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/a",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 29,
                  "createdAt": "2026-12-07T09:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/b",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 3,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 28,
                  "createdAt": "2026-12-07T08:00:00Z",
                  "closedAt": "2026-12-07T18:00:00Z",
                  "baseRefName": "main",
                  "headRefName": "feat/c",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 502,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-07T11:00:00Z",
            "run_started_at": "2026-12-07T11:00:00Z",
            "updated_at": "2026-12-07T11:05:00Z",
            "head_branch": "feat/c",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "runs_per_pull_request" has count 1, median 1, p90 1 and max 1
    And the count "runs_without_pull_request" is 0

  Scenario: Pull request made during the read is ignored
    Given the script starts at "2026-12-07T19:10:00.400Z"
    And an open pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 2,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                { "number": 41, "isDraft": false, "createdAt": "2026-12-07T19:10:01Z" },
                { "number": 40, "isDraft": false, "createdAt": "2026-12-07T18:00:00Z" }
              ]
            }
          }
        }
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "open_pull_requests.total" is 1

  Scenario: Short page with a newer pull request E cannot cover missing C
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 4,
              "pageInfo": { "hasNextPage": true, "endCursor": "c1" },
              "nodes": [
                {
                  "number": 4,
                  "createdAt": "2026-12-07T10:04:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "a",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 3,
                  "createdAt": "2026-12-07T10:03:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "b",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 4,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 1,
                  "createdAt": "2026-12-07T10:01:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "d",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 5,
                  "createdAt": "2026-12-07T10:05:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "e",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "Start the script again"

  # --- Job classes and waits (Task 2.4) ---

  Scenario: Attempt 2 of run 47402576247 with carried lint job and macOS job wait of 305s
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 47402576247,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-06T18:53:52Z",
            "run_started_at": "2026-12-06T21:27:01Z",
            "updated_at": "2026-12-06T21:40:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 47402576247 started at "2026-12-06T18:53:52Z"
    And a jobs page JSON for run 47402576247 attempt 1:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 1001,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T18:53:52Z",
            "started_at": "2026-12-06T18:53:54Z",
            "completed_at": "2026-12-06T18:55:00Z",
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 47402576247:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 1001,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T21:27:04Z",
            "started_at": "2026-12-06T18:53:54Z",
            "completed_at": "2026-12-06T18:55:00Z",
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 1002,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T21:27:04Z",
            "started_at": "2026-12-06T21:32:09Z",
            "completed_at": "2026-12-06T21:39:00Z",
            "runner_id": 22,
            "labels": ["macos-latest"],
            "steps": [{"name": "Smoke"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.rerun" is 1
    And the group "run_wait" is empty
    And the group "run_time.full" is empty
    And the group "run_time.light" is empty
    And the count "jobs.carried_over" is 1
    And the group "job_wait.all" has count 1, median 305, p90 305 and max 305
    And the group "job_wait.macos" has count 1, median 305, p90 305 and max 305

  Scenario: macOS job that waits 663 seconds
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 601,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T18:44:20Z",
            "run_started_at": "2026-12-06T18:44:20Z",
            "updated_at": "2026-12-06T19:00:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 601:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 6011,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T18:44:25Z",
            "started_at": "2026-12-06T18:55:28Z",
            "completed_at": "2026-12-06T18:59:00Z",
            "runner_id": 33,
            "labels": ["macos-latest"],
            "steps": [{"name": "Smoke"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "job_wait.all" has count 1, median 663, p90 663 and max 663
    And the group "job_wait.macos" has count 1, median 663, p90 663 and max 663

  Scenario: Job without a machine (run 47892527156) and job cancelled before it waits (job 146891157427)
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 47892527156,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 1,
            "created_at": "2026-12-06T18:37:00Z",
            "run_started_at": "2026-12-06T18:37:00Z",
            "updated_at": "2026-12-06T18:43:00Z",
            "head_branch": "feat/x",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 47892527156:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 2001,
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-06T18:37:11Z",
            "started_at": "2026-12-06T18:37:11Z",
            "completed_at": "2026-12-06T18:42:57Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          },
          {
            "id": 146891157427,
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-06T18:42:58Z",
            "started_at": null,
            "completed_at": "2026-12-06T18:42:57Z",
            "runner_id": null,
            "labels": ["ubuntu-latest"],
            "steps": []
          },
          {
            "id": 2003,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T18:42:57Z",
            "started_at": null,
            "completed_at": "2026-12-06T18:42:57Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.cancelled" is 1
    And the group "job_wait.all" is empty
    And the group "jobs_without_machine.macos" has count 1, median 346, p90 346 and max 346
    And the group "jobs_without_machine.linux" is empty
    And the count "jobs.not_measured" is 1
    And the count "jobs.skipped" is 1
    And the count "jobs.total" is 3

  Scenario: Run in progress with a completed lint job, running test job, and queued macOS job
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 602,
            "event": "push",
            "status": "in_progress",
            "conclusion": null,
            "run_attempt": 1,
            "created_at": "2026-12-07T10:00:00Z",
            "run_started_at": "2026-12-07T10:00:00Z",
            "updated_at": "2026-12-07T10:02:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 602:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 6021,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-07T10:00:00Z",
            "started_at": "2026-12-07T10:00:03Z",
            "completed_at": "2026-12-07T10:01:00Z",
            "runner_id": 10,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 6022,
            "status": "in_progress",
            "conclusion": null,
            "created_at": "2026-12-07T10:01:00Z",
            "started_at": "2026-12-07T10:01:07Z",
            "completed_at": null,
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          },
          {
            "id": 6023,
            "status": "queued",
            "conclusion": null,
            "created_at": "2026-12-07T10:01:00Z",
            "started_at": null,
            "completed_at": null,
            "runner_id": null,
            "labels": ["macos-latest"],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.active" is 1
    And the group "run_wait" has count 1, median 3, p90 3 and max 3
    And the group "run_time.full" is empty
    And the group "run_time.light" is empty
    And the group "job_wait.all" has count 2, median 3, p90 7 and max 7
    And the count "jobs.waiting" is 1

  # --- Run kinds and run time (Task 2.5) ---

  Scenario: Full run wait of 25s and time of 1270s
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 701,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T18:42:56Z",
            "run_started_at": "2026-12-06T18:42:56Z",
            "updated_at": "2026-12-06T19:04:06Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 701:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 7011,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T18:42:56Z",
            "started_at": "2026-12-06T18:43:21Z",
            "completed_at": "2026-12-06T18:45:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7012,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T18:45:00Z",
            "started_at": "2026-12-06T18:45:05Z",
            "completed_at": "2026-12-06T19:04:06Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "run_wait" has count 1, median 25, p90 25 and max 25
    And the group "run_time.full" has count 1, median 1270, p90 1270 and max 1270

  Scenario: Light run 47599030270 with a skipped macOS job goes in run_time.light
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 47599030270,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T02:35:42Z",
            "run_started_at": "2026-12-06T02:35:42Z",
            "updated_at": "2026-12-06T02:36:38Z",
            "head_branch": "docs/x",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 47599030270:
      """json
      {
        "total_count": 4,
        "jobs": [
          {
            "id": 7021,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T02:35:42Z",
            "started_at": "2026-12-06T02:35:44Z",
            "completed_at": "2026-12-06T02:36:38Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7022,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T02:36:38Z",
            "started_at": null,
            "completed_at": "2026-12-06T02:36:38Z",
            "runner_id": null,
            "labels": ["macos-latest"],
            "steps": []
          },
          {
            "id": 7023,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T02:36:38Z",
            "started_at": null,
            "completed_at": "2026-12-06T02:36:38Z",
            "runner_id": null,
            "labels": ["ubuntu-latest"],
            "steps": []
          },
          {
            "id": 7024,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T02:36:38Z",
            "started_at": null,
            "completed_at": "2026-12-06T02:36:38Z",
            "runner_id": null,
            "labels": ["windows-latest"],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "run_time.light" has count 1, median 56, p90 56 and max 56
    And the group "run_time.light_with_macos" is empty
    And the group "run_time.full" is empty

  Scenario: Light run 47451590127 with started macOS smoke jobs goes in run_time.light_with_macos
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 47451590127,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T12:00:00Z",
            "run_started_at": "2026-12-06T12:00:00Z",
            "updated_at": "2026-12-06T12:05:55Z",
            "head_branch": "feat/y",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 47451590127:
      """json
      {
        "total_count": 5,
        "jobs": [
          {
            "id": 7031,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T12:00:00Z",
            "started_at": "2026-12-06T12:00:02Z",
            "completed_at": "2026-12-06T12:01:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7032,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T12:01:00Z",
            "started_at": "2026-12-06T12:01:30Z",
            "completed_at": "2026-12-06T12:05:55Z",
            "runner_id": 2,
            "labels": ["macos-latest"],
            "steps": [{"name": "Smoke"}]
          },
          {
            "id": 7033,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T12:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T12:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 7034,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T12:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T12:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 7035,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T12:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T12:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "run_time.light_with_macos" has count 1, median 355, p90 355 and max 355
    And the group "run_time.light" is empty

  Scenario: Light run without a macOS job goes in run_time.light
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 7039,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T13:00:00Z",
            "run_started_at": "2026-12-06T13:00:00Z",
            "updated_at": "2026-12-06T13:01:01Z",
            "head_branch": "docs/z",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 7039:
      """json
      {
        "total_count": 5,
        "jobs": [
          {
            "id": 70391,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T13:00:00Z",
            "started_at": "2026-12-06T13:00:02Z",
            "completed_at": "2026-12-06T13:01:01Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 70392,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T13:01:00Z",
            "started_at": "2026-12-06T13:01:01Z",
            "completed_at": "2026-12-06T13:01:01Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "ci-ok"}]
          },
          {
            "id": 70393,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T13:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T13:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 70394,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T13:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T13:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 70395,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T13:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T13:01:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "run_time.light" has count 1, median 61, p90 61 and max 61
    And the group "run_time.light_with_macos" is empty

  Scenario: Failed run 47780469834 with majority skipped jobs has unknown scope and keeps run_wait
    Given a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 47780469834,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-06T08:27:09Z",
            "run_started_at": "2026-12-06T08:27:09Z",
            "updated_at": "2026-12-06T08:28:11Z",
            "head_branch": "feat/broken",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 47780469834:
      """json
      {
        "total_count": 4,
        "jobs": [
          {
            "id": 7041,
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-06T08:27:09Z",
            "started_at": "2026-12-06T08:27:11Z",
            "completed_at": "2026-12-06T08:28:11Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7042,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T08:28:11Z",
            "started_at": null,
            "completed_at": "2026-12-06T08:28:11Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 7043,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T08:28:11Z",
            "started_at": null,
            "completed_at": "2026-12-06T08:28:11Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 7044,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T08:28:11Z",
            "started_at": null,
            "completed_at": "2026-12-06T08:28:11Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.scope_unknown" is 1
    And the group "run_wait" has count 1, median 2, p90 2 and max 2
    And the group "run_time.full" is empty
    And the group "run_time.light" is empty
    And the group "run_time.light_with_macos" is empty

  Scenario: Failed run with no skipped job and passed run with 1 skipped job are both full runs
    Given a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 705,
            "event": "push",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:10:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 706,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T11:00:00Z",
            "run_started_at": "2026-12-06T11:00:00Z",
            "updated_at": "2026-12-06T11:20:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 705:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 7051,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T10:00:00Z",
            "started_at": "2026-12-06T10:00:02Z",
            "completed_at": "2026-12-06T10:02:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7052,
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-06T10:02:00Z",
            "started_at": "2026-12-06T10:02:02Z",
            "completed_at": "2026-12-06T10:10:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 706:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 7061,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T11:00:00Z",
            "started_at": "2026-12-06T11:00:02Z",
            "completed_at": "2026-12-06T11:02:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Lint"}]
          },
          {
            "id": 7062,
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-06T11:02:00Z",
            "started_at": "2026-12-06T11:02:02Z",
            "completed_at": "2026-12-06T11:20:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          },
          {
            "id": 7063,
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-06T11:02:00Z",
            "started_at": null,
            "completed_at": "2026-12-06T11:02:00Z",
            "runner_id": null,
            "labels": ["macos-latest"],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "run_time.full" has count 2, median 600, p90 1200 and max 1200

  # --- Pull request attribution (Task 2.6) ---

  Scenario: Three pushes to one pull request with two cancelled
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 2,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 50,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": "2026-12-06T12:00:00Z",
                  "baseRefName": "main",
                  "headRefName": "feat/busy",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 49,
                  "createdAt": "2026-12-04T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/idle",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 3,
        "workflow_runs": [
          {
            "id": 801,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:00:00Z",
            "run_started_at": "2026-12-06T09:00:00Z",
            "updated_at": "2026-12-06T09:05:00Z",
            "head_branch": "feat/busy",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 802,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:10:00Z",
            "run_started_at": "2026-12-06T09:10:00Z",
            "updated_at": "2026-12-06T09:15:00Z",
            "head_branch": "feat/busy",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 803,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:20:00Z",
            "run_started_at": "2026-12-06T09:20:00Z",
            "updated_at": "2026-12-06T09:30:00Z",
            "head_branch": "feat/busy",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.cancelled" is 2
    And the group "runs_per_pull_request" has count 1, median 3, p90 3 and max 3
    And the count "runs_without_pull_request" is 0

  Scenario: Two sequential pull requests from one branch count as 1 and 1
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 2,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 47,
                  "createdAt": "2026-12-06T12:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/reused",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 41,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": "2026-12-06T11:00:00Z",
                  "baseRefName": "main",
                  "headRefName": "feat/reused",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 811,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:00:00Z",
            "run_started_at": "2026-12-06T09:00:00Z",
            "updated_at": "2026-12-06T09:10:00Z",
            "head_branch": "feat/reused",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 812,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T13:00:00Z",
            "run_started_at": "2026-12-06T13:00:00Z",
            "updated_at": "2026-12-06T13:10:00Z",
            "head_branch": "feat/reused",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the group "runs_per_pull_request" has count 2, median 1, p90 1 and max 1

  Scenario: Named pull request, base branch disambiguation, base change history, and non-PR events
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 7,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 58,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/truncated-history",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 25, "nodes": [] }
                },
                {
                  "number": 57,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/ambiguous",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 56,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/ambiguous",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 55,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "release/0.9",
                  "headRefName": "feat/two-bases",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 54,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/two-bases",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                },
                {
                  "number": 53,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/swapped",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": {
                    "filteredCount": 1,
                    "nodes": [
                      {
                        "createdAt": "2026-12-06T12:00:00Z",
                        "previousRefName": "release/0.9",
                        "currentRefName": "main"
                      }
                    ]
                  }
                },
                {
                  "number": 52,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "release/1.0",
                  "headRefName": "feat/swapped",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": {
                    "filteredCount": 1,
                    "nodes": [
                      {
                        "createdAt": "2026-12-06T12:00:00Z",
                        "previousRefName": "main",
                        "currentRefName": "release/1.0"
                      }
                    ]
                  }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 9,
        "workflow_runs": [
          {
            "id": 821,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/swapped",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 52 }]
          },
          {
            "id": 822,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T11:00:00Z",
            "run_started_at": "2026-12-06T11:00:00Z",
            "updated_at": "2026-12-06T11:05:00Z",
            "head_branch": "feat/swapped",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 823,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/two-bases",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 824,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/other-branch",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 60 }]
          },
          {
            "id": 825,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/ambiguous",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 826,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/truncated-history",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 827,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/orphan",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 828,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 829,
            "event": "workflow_dispatch",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/two-bases",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.total" is 9
    # PR 52 got runs 821 (named) and 822 (base was main at 11:00); PR 54 got 823; PR 60 got 824 -> counts [1, 1, 2]
    And the group "runs_per_pull_request" has count 3, median 1, p90 2 and max 2
    # Runs 825 (two candidates), 826 (truncated base history), 827 (orphan) -> 3 without PR; 828 (push) and 829 (dispatch) excluded
    And the count "runs_without_pull_request" is 3

  Scenario: Open draft pull request with null headRepository is counted and does not crash
    Given an open pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 70,
                  "isDraft": true,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "headRepository": null
                }
              ]
            }
          }
        }
      }
      """
    And an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 70,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/deleted-fork",
                  "headRepository": null,
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 831,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:00:00Z",
            "run_started_at": "2026-12-06T09:00:00Z",
            "updated_at": "2026-12-06T09:05:00Z",
            "head_branch": "feat/deleted-fork",
            "head_repository": null,
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "open_pull_requests.total" is 1
    And the count "open_pull_requests.draft" is 1
    And the count "runs_without_pull_request" is 1

  Scenario: Closed pull request with null headRepository and no open pull requests
    Given an open pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 0,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": []
            }
          }
        }
      }
      """
    And an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 71,
                  "createdAt": "2026-12-05T08:00:00Z",
                  "closedAt": "2026-12-05T10:00:00Z",
                  "baseRefName": "main",
                  "headRefName": "feat/old-fork",
                  "headRepository": null,
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "open_pull_requests.total" is 0
    And the count "open_pull_requests.draft" is 0

  Scenario: Base change in the same second as the run leaves base unknown
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 72,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "feat/same-second",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": {
                    "filteredCount": 1,
                    "nodes": [
                      {
                        "createdAt": "2026-12-06T10:00:00Z",
                        "previousRefName": "release/0.9",
                        "currentRefName": "main"
                      }
                    ]
                  }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 832,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T10:00:00Z",
            "run_started_at": "2026-12-06T10:00:00Z",
            "updated_at": "2026-12-06T10:05:00Z",
            "head_branch": "feat/same-second",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs_without_pull_request" is 1
    And the group "runs_per_pull_request" is empty

  # --- Summary values (Task 2.7) ---

  Scenario: Five waits
    When the script summarizes the values "10, 20, 30, 40, 100"
    Then the summary has count 5, median 30, p90 100 and max 100

  Scenario: Four values
    When the script summarizes the values "10, 20, 30, 40"
    Then the summary has count 4, median 20, p90 40 and max 40

  Scenario: Group without a value
    When the script summarizes the values ""
    Then the summary is empty

  # --- Report forms and privacy (Task 2.8) ---

  Scenario: JSON for an agent and numbers only
    Given an all pull requests page JSON:
      """json
      {
        "data": {
          "repository": {
            "pullRequests": {
              "totalCount": 1,
              "pageInfo": { "hasNextPage": false, "endCursor": null },
              "nodes": [
                {
                  "number": 99,
                  "createdAt": "2026-12-06T08:00:00Z",
                  "closedAt": null,
                  "baseRefName": "main",
                  "headRefName": "alice-secret-branch-name",
                  "headRepository": { "nameWithOwner": "moonrockz/mission-control" },
                  "timelineItems": { "filteredCount": 0, "nodes": [] }
                }
              ]
            }
          }
        }
      }
      """
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 9901,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 1,
            "created_at": "2026-12-06T09:00:00Z",
            "run_started_at": "2026-12-06T09:00:00Z",
            "updated_at": "2026-12-06T09:10:00Z",
            "head_branch": "alice-secret-branch-name",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [],
            "actor": { "login": "alice-author" },
            "display_title": "Secret PR title"
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the JSON and text reports share the exact measurement names
    And the JSON report group "job_wait.windows" has only the field count
    And neither the text report nor the JSON report contains "alice-secret-branch-name"
    And neither the text report nor the JSON report contains "alice-author"
    And neither the text report nor the JSON report contains "Secret PR title"
    And neither the text report nor the JSON report contains "99"

  # --- Pure external-read failure decisions (Task 3.1) ---

  Scenario: No remote origin
    When reading remote origin fails with "error: No such remote 'origin'"
    Then the exit code is 1
    And standard output is empty
    And standard error contains "remote `origin`"

  Scenario: No network
    When running "gh api repos/moonrockz/mission-control/actions/workflows/ci.yml/runs" fails with stderr "error connecting to api.github.com"
    Then the exit code is 1
    And standard output is empty
    And standard error contains "gh api repos/moonrockz/mission-control/actions/workflows/ci.yml/runs"
    And standard error contains "error connecting to api.github.com"

  Scenario: No login
    When running "gh repo view moonrockz/mission-control --json nameWithOwner" fails with stderr "To get started with GitHub CLI, please run:  gh auth login"
    Then the exit code is 1
    And standard output is empty
    And standard error contains "gh auth login"

  Scenario: One failed read of many
    When one job read of three fails
    Then the exit code is 1
    And standard output is empty
    And standard error contains "HTTP 502"

  # --- Failure classification and retry cost (observe-ci-failures-and-retries) ---

  Scenario: Retry-recovered multi-attempt run excludes ci-ok and preserves latest-attempt job total
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 49350527336,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T17:40:02Z",
            "run_started_at": "2026-12-14T18:11:23Z",
            "updated_at": "2026-12-14T18:38:59Z",
            "head_branch": "campaign/moonbase-setup/integration",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 224 }]
          }
        ]
      }
      """
    And attempt 1 of run 49350527336 started at "2026-12-14T17:40:02Z"
    And a jobs page JSON for run 49350527336 attempt 1:
      """json
      {
        "total_count": 15,
        "jobs": [
          {
            "id": 151871751301,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:40:05Z",
            "started_at": "2026-12-14T17:40:10Z",
            "completed_at": "2026-12-14T17:41:55Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751302,
            "name": "Build (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:46:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751303,
            "name": "Build (portable)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:45:00Z",
            "runner_id": 3,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751304,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:50:00Z",
            "runner_id": 4,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751305,
            "name": "Test (portable)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:51:00Z",
            "runner_id": 5,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751306,
            "name": "Test task scripts",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:47:00Z",
            "runner_id": 6,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751307,
            "name": "Smoke tests (Linux) / Smoke tests (ubuntu-latest)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:58:00Z",
            "runner_id": 7,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751308,
            "name": "Site / Build site",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:44:00Z",
            "runner_id": 8,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751309,
            "name": "Binaries / Build native linux",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T17:42:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751310,
            "name": "Cross-build release outputs",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T17:42:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751311,
            "name": "Smoke tests (Windows)",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T17:42:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751312,
            "name": "Smoke tests (macOS)",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T17:42:00Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751345,
            "name": "Test Rego policy modules",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:04Z",
            "completed_at": "2026-12-14T17:42:47Z",
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751421,
            "name": "Test browser (chromium, webkit, firefox)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T17:42:00Z",
            "started_at": "2026-12-14T17:42:04Z",
            "completed_at": "2026-12-14T18:07:37Z",
            "runner_id": 12,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151891954053,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:09:10Z",
            "started_at": "2026-12-14T18:09:12Z",
            "completed_at": "2026-12-14T18:09:18Z",
            "runner_id": 13,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 49350527336 attempt 2:
      """json
      {
        "total_count": 15,
        "jobs": [
          {
            "id": 151871751301,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:40:10Z",
            "completed_at": "2026-12-14T17:41:55Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751302,
            "name": "Build (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:46:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751303,
            "name": "Build (portable)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:45:00Z",
            "runner_id": 3,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751304,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:50:00Z",
            "runner_id": 4,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751305,
            "name": "Test (portable)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:51:00Z",
            "runner_id": 5,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751306,
            "name": "Test task scripts",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:47:00Z",
            "runner_id": 6,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751307,
            "name": "Smoke tests (Linux) / Smoke tests (ubuntu-latest)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:58:00Z",
            "runner_id": 7,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751308,
            "name": "Site / Build site",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T17:42:05Z",
            "completed_at": "2026-12-14T17:44:00Z",
            "runner_id": 8,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151871751309,
            "name": "Binaries / Build native linux",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": null,
            "completed_at": "2026-12-14T18:11:25Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751310,
            "name": "Cross-build release outputs",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": null,
            "completed_at": "2026-12-14T18:11:25Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751311,
            "name": "Smoke tests (Windows)",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": null,
            "completed_at": "2026-12-14T18:11:25Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151871751312,
            "name": "Smoke tests (macOS)",
            "status": "completed",
            "conclusion": "skipped",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": null,
            "completed_at": "2026-12-14T18:11:25Z",
            "runner_id": null,
            "labels": [],
            "steps": []
          },
          {
            "id": 151899000001,
            "name": "Test Rego policy modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T18:11:30Z",
            "completed_at": "2026-12-14T18:13:00Z",
            "runner_id": 21,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151899000002,
            "name": "Test browser (chromium, webkit, firefox)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:11:25Z",
            "started_at": "2026-12-14T18:11:30Z",
            "completed_at": "2026-12-14T18:38:00Z",
            "runner_id": 22,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 151899000003,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:38:50Z",
            "started_at": "2026-12-14T18:38:52Z",
            "completed_at": "2026-12-14T18:38:59Z",
            "runner_id": 23,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the count "runs.rerun" is 1
    And the count "jobs.total" is 15
    And the count "jobs.carried_over" is 8
    And the count "jobs.skipped" is 4
    And the count "jobs.waiting" is 0
    And the count "jobs.not_measured" is 0
    And the group "job_wait.all" has count 3, median 5, p90 5 and max 5
    And the count "run_failures.passed_first_attempt" is 0
    And the count "run_failures.retry_recovered" is 1
    And the count "run_failures.rerun_without_failure" is 0
    And the count "run_failures.failed_terminal" is 0
    And the count "run_failures.runner_starved_runs" is 0
    And the group "retry_cost" has count 1, median 1881, p90 1881 and max 1881
    And the failed job "Test Rego policy modules" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0
    And the failed job "Test browser (chromium, webkit, firefox)" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0
    And the failed job "ci-ok" is not reported

  Scenario: Coverage-expansion rerun without prior failure is not counted as recovery or retry cost
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 50001,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T17:00:00Z",
            "run_started_at": "2026-12-14T17:30:00Z",
            "updated_at": "2026-12-14T17:40:00Z",
            "head_branch": "feat/expand",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 300 }]
          }
        ]
      }
      """
    And attempt 1 of run 50001 started at "2026-12-14T17:00:00Z"
    And a jobs page JSON for run 50001 attempt 1:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 500011,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:00:02Z",
            "started_at": "2026-12-14T17:00:05Z",
            "completed_at": "2026-12-14T17:01:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 50001 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 500012,
            "name": "Smoke tests (macOS) / Smoke tests (macos-latest)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:30:02Z",
            "started_at": "2026-12-14T17:30:10Z",
            "completed_at": "2026-12-14T17:39:00Z",
            "runner_id": 2,
            "labels": ["macos-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the count "run_failures.rerun_without_failure" is 1
    And the count "run_failures.retry_recovered" is 0
    And the count "failed_jobs.count" is 0
    And the group "retry_cost" is empty
    And the JSON report group "retry_cost" has only the field count

  Scenario: Mixed recovery and repeated runner starvation across two attempts
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 48369779354,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 2,
            "created_at": "2026-12-14T15:00:00Z",
            "run_started_at": "2026-12-14T15:25:00Z",
            "updated_at": "2026-12-14T15:40:00Z",
            "head_branch": "feat/mixed",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 210 }]
          }
        ]
      }
      """
    And attempt 1 of run 48369779354 started at "2026-12-14T15:00:00Z"
    And a jobs page JSON for run 48369779354 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 148539889603,
            "name": "Smoke tests (Linux) / Smoke tests (ubuntu-latest)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T15:01:00Z",
            "started_at": "2026-12-14T15:01:05Z",
            "completed_at": "2026-12-14T15:10:00Z",
            "runner_id": 10,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 148539889604,
            "name": "Smoke tests (macOS) / Smoke tests (macos-latest)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T15:01:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T15:16:00Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          }
        ]
      }
      """
    And a jobs page JSON for run 48369779354 attempt 2:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 148558390167,
            "name": "Smoke tests (Linux) / Smoke tests (ubuntu-latest)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T15:25:05Z",
            "started_at": "2026-12-14T15:25:10Z",
            "completed_at": "2026-12-14T15:35:00Z",
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 148558390168,
            "name": "Smoke tests (macOS) / Smoke tests (macos-latest)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T15:25:05Z",
            "started_at": null,
            "completed_at": "2026-12-14T15:40:00Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          },
          {
            "id": 148558390169,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T15:25:05Z",
            "started_at": "2026-12-14T15:00:05Z",
            "completed_at": "2026-12-14T15:01:00Z",
            "runner_id": 12,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "run_failures.failed_terminal" is 1
    And the count "run_failures.runner_starved_runs" is 1
    And the count "jobs.carried_over" is 1
    And the failed job "Smoke tests (macOS)" has total 2, retry_recovered 0, terminal 0, unresolved 0 and starved 2
    And the failed job "Smoke tests (Linux)" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0
    And the failed job "Lint and validate" is not reported
    And the failed jobs order is "Smoke tests (macOS) | Smoke tests (Linux)"

  Scenario: Prior failure followed by cancelled retry is recorded as unresolved
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 49121702234,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 2,
            "created_at": "2026-12-14T14:00:00Z",
            "run_started_at": "2026-12-14T14:20:00Z",
            "updated_at": "2026-12-14T14:25:00Z",
            "head_branch": "feat/cancel",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 215 }]
          }
        ]
      }
      """
    And attempt 1 of run 49121702234 started at "2026-12-14T14:00:00Z"
    And a jobs page JSON for run 49121702234 attempt 1:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 151105303777,
            "name": "Test browser (chromium, webkit, firefox)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T14:01:00Z",
            "started_at": "2026-12-14T14:01:05Z",
            "completed_at": "2026-12-14T14:18:00Z",
            "runner_id": 15,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 49121702234 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 151115561278,
            "name": "Test browser (chromium, webkit, firefox)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T14:20:05Z",
            "started_at": "2026-12-14T14:20:10Z",
            "completed_at": "2026-12-14T14:25:00Z",
            "runner_id": 16,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "runs.cancelled" is 1
    And the count "run_failures.failed_terminal" is 0
    And the failed job "Test browser (chromium, webkit, firefox)" has total 1, retry_recovered 0, terminal 0, unresolved 1 and starved 0

  Scenario: Prior-attempt runner starvation uses attempt 1 start time and cancelled run counts starvation
    Given the script starts at "2026-12-14T22:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 47402576247,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:54:00Z",
            "run_started_at": "2026-12-14T21:27:01Z",
            "updated_at": "2026-12-14T21:40:00Z",
            "head_branch": "feat/starve",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 201 }]
          },
          {
            "id": 47402576248,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 1,
            "created_at": "2026-12-14T19:00:00Z",
            "run_started_at": "2026-12-14T19:00:00Z",
            "updated_at": "2026-12-14T19:06:00Z",
            "head_branch": "feat/cancel-starve",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": [{ "number": 202 }]
          }
        ]
      }
      """
    And attempt 1 of run 47402576247 started at "2026-12-14T18:54:00Z"
    And a jobs page JSON for run 47402576247 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 740001,
            "name": "Smoke tests (macOS)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T18:54:20Z",
            "started_at": "2026-12-14T18:54:29Z",
            "completed_at": "2026-12-14T19:10:00Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          },
          {
            "id": 740002,
            "name": "Smoke tests (macOS)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T18:54:20Z",
            "started_at": "2026-12-14T18:54:29Z",
            "completed_at": "2026-12-14T19:10:05Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          }
        ]
      }
      """
    And a jobs page JSON for run 47402576247 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 740003,
            "name": "Smoke tests (macOS)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T21:27:05Z",
            "started_at": "2026-12-14T21:28:00Z",
            "completed_at": "2026-12-14T21:39:00Z",
            "runner_id": 44,
            "labels": ["macos-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 47402576248 attempt 1:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 740010,
            "name": "Smoke tests (Windows)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T19:00:00Z",
            "started_at": null,
            "completed_at": "2026-12-14T19:05:46Z",
            "runner_id": 0,
            "labels": ["windows-latest"],
            "steps": []
          },
          {
            "id": 740011,
            "name": "Smoke tests (Windows)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T19:00:10Z",
            "started_at": null,
            "completed_at": null,
            "runner_id": 0,
            "labels": ["windows-latest"],
            "steps": []
          },
          {
            "id": 740012,
            "name": "Smoke tests (Windows)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T19:00:10Z",
            "started_at": null,
            "completed_at": "2026-12-14T19:00:05Z",
            "runner_id": 0,
            "labels": ["windows-latest"],
            "steps": []
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 0
    And the count "run_failures.runner_starved_runs" is 2
    And the count "run_failures.retry_recovered" is 1
    And the failed job "Smoke tests (macOS)" has total 2, retry_recovered 0, terminal 0, unresolved 0 and starved 2
    And the failed job "Smoke tests (Windows)" has total 1, retry_recovered 0, terminal 0, unresolved 0 and starved 1

  Scenario: Sensitive raw job names are redacted to canonical other and failed jobs are deterministically ordered
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 60001,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:00:00Z",
            "updated_at": "2026-12-14T18:05:00Z",
            "head_branch": "alice-secret-branch-name",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 60002,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-14T18:10:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "feat/tie",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 60001 attempt 1:
      """json
      {
        "total_count": 3,
        "jobs": [
          {
            "id": 600011,
            "name": "Test alice-secret-branch-name Secret PR title",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 600012,
            "name": "Site",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 600013,
            "name": "Build (native)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 3,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 60002 attempt 1:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 600021,
            "name": "Site",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:02Z",
            "completed_at": "2026-12-14T18:12:00Z",
            "runner_id": 4,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And neither the text report nor the JSON report contains "alice-secret-branch-name"
    And neither the text report nor the JSON report contains "Secret PR title"
    And the failed job "Site" has total 2, retry_recovered 0, terminal 2, unresolved 0 and starved 0
    And the failed job "Build (native)" has total 1, retry_recovered 0, terminal 1, unresolved 0 and starved 0
    And the failed job "other" has total 1, retry_recovered 0, terminal 1, unresolved 0 and starved 0
    And the failed jobs order is "Site | Build (native) | other"

  Scenario: Incomplete prior-attempt job list fails cleanly with exit code 1
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70001,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70001 started at "2026-12-14T18:00:00Z"
    And a jobs page JSON for run 70001 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700011,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:01:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 70001 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 700012,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:02Z",
            "completed_at": "2026-12-14T18:11:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "jobs"

  Scenario: Aggregate gate ci-ok is excluded when a carried-over non-gate failure caused it to fail
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70002,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "feat/carried",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70002 started at "2026-12-14T18:00:00Z"
    And a jobs page JSON for run 70002 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700021,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 700022,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:02:01Z",
            "started_at": "2026-12-14T18:02:02Z",
            "completed_at": "2026-12-14T18:02:05Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Gate"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 70002 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700021,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:02Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 700023,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:02Z",
            "completed_at": "2026-12-14T18:10:05Z",
            "runner_id": 3,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Gate"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the count "run_failures.failed_terminal" is 1
    And the failed job "Lint and validate" has total 1, retry_recovered 0, terminal 1, unresolved 0 and starved 0
    And the failed jobs order is "Lint and validate"

  Scenario: Cancelled upstream job suppresses aggregate gate ci-ok while standalone ci-ok failure is preserved
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 70003,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "cancelled",
            "run_attempt": 1,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:00:00Z",
            "updated_at": "2026-12-14T18:05:00Z",
            "head_branch": "feat/cancelled-gate",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          },
          {
            "id": 70007,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "feat/standalone-gate",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 70003 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700031,
            "name": "Test browser (chromium, webkit, firefox)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:05Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 10,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          },
          {
            "id": 700032,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:02:01Z",
            "started_at": "2026-12-14T18:02:02Z",
            "completed_at": "2026-12-14T18:02:05Z",
            "runner_id": 11,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Gate"}]
          }
        ]
      }
      """
    And attempt 1 of run 70007 started at "2026-12-14T18:00:00Z"
    And a jobs page JSON for run 70007 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700071,
            "name": "Build (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:00:01Z",
            "started_at": "2026-12-14T18:00:05Z",
            "completed_at": "2026-12-14T18:02:00Z",
            "runner_id": 12,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Build"}]
          },
          {
            "id": 700072,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T18:02:01Z",
            "started_at": "2026-12-14T18:02:02Z",
            "completed_at": "2026-12-14T18:02:05Z",
            "runner_id": 13,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Gate"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 70007 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700073,
            "name": "Build (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:05Z",
            "completed_at": "2026-12-14T18:12:00Z",
            "runner_id": 14,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Build"}]
          },
          {
            "id": 700074,
            "name": "ci-ok",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:12:01Z",
            "started_at": "2026-12-14T18:12:02Z",
            "completed_at": "2026-12-14T18:12:05Z",
            "runner_id": 15,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Gate"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the count "runs.cancelled" is 1
    And the count "run_failures.retry_recovered" is 1
    And the count "run_failures.rerun_without_failure" is 0
    And the group "retry_cost" has count 1, median 600, p90 600 and max 600
    And the failed job "ci-ok" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0

  Scenario: Three-attempt run uses intermediate attempt start time and does not duplicate carried failures
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70004,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 3,
            "created_at": "2026-12-14T16:00:00Z",
            "run_started_at": "2026-12-14T17:30:00Z",
            "updated_at": "2026-12-14T17:45:00Z",
            "head_branch": "feat/three",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70004 started at "2026-12-14T16:00:00Z"
    And attempt 2 of run 70004 started at "2026-12-14T16:45:00Z"
    And a jobs page JSON for run 70004 attempt 1:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 700041,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:05Z",
            "started_at": "2026-12-14T16:00:10Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          }
        ]
      }
      """
    And a jobs page JSON for run 70004 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700041,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:45:01Z",
            "started_at": "2026-12-14T16:00:10Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          },
          {
            "id": 700042,
            "name": "Smoke tests (macOS) / Smoke tests (macos-latest)",
            "status": "completed",
            "conclusion": "cancelled",
            "created_at": "2026-12-14T16:45:05Z",
            "started_at": "2026-12-14T16:45:10Z",
            "completed_at": "2026-12-14T16:55:00Z",
            "runner_id": 0,
            "labels": ["macos-latest"],
            "steps": []
          }
        ]
      }
      """
    And a jobs page JSON for run 70004 attempt 3:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700043,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:30:05Z",
            "started_at": "2026-12-14T17:30:10Z",
            "completed_at": "2026-12-14T17:38:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Test"}]
          },
          {
            "id": 700044,
            "name": "Smoke tests (macOS) / Smoke tests (macos-latest)",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:30:05Z",
            "started_at": "2026-12-14T17:31:00Z",
            "completed_at": "2026-12-14T17:44:00Z",
            "runner_id": 3,
            "labels": ["macos-latest"],
            "steps": [{"name": "Smoke"}]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the count "run_failures.retry_recovered" is 1
    And the count "run_failures.runner_starved_runs" is 1
    And the group "retry_cost" has count 1, median 5400, p90 5400 and max 5400
    And the failed job "Test (native)" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0
    And the failed job "Smoke tests (macOS)" has total 1, retry_recovered 0, terminal 0, unresolved 0 and starved 1

  Scenario: Failed prior-attempt metadata read fails cleanly with exit code 1
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70005,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And reading attempt 1 metadata for run 70005 fails with "HTTP 502: Bad Gateway"
    And a jobs page JSON for run 70005 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 700051,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:02Z",
            "completed_at": "2026-12-14T18:11:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "502"

  Scenario: Failed prior-attempt jobs read fails cleanly with exit code 1
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70006,
            "event": "push",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T18:00:00Z",
            "run_started_at": "2026-12-14T18:10:00Z",
            "updated_at": "2026-12-14T18:15:00Z",
            "head_branch": "main",
            "head_repository": { "full_name": "moonrockz/mission-control" },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70006 started at "2026-12-14T18:00:00Z"
    And reading jobs for run 70006 attempt 1 fails with "HTTP 503: Service Unavailable"
    And a jobs page JSON for run 70006 attempt 2:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 700061,
            "name": "Lint and validate",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T18:10:01Z",
            "started_at": "2026-12-14T18:10:02Z",
            "completed_at": "2026-12-14T18:11:00Z",
            "runner_id": 2,
            "labels": ["ubuntu-latest"],
            "steps": [{"name": "Run"}]
          }
        ]
      }
      """
    When the script measures the data
    Then the exit code is 1
    And standard output is empty
    And standard error contains "503"

  Scenario: The name of a job before the split and the name of its part give one entry
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 2,
        "workflow_runs": [
          {
            "id": 70010,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-14T16:00:00Z",
            "run_started_at": "2026-12-14T16:00:00Z",
            "updated_at": "2026-12-14T16:15:00Z",
            "head_branch": "feat/parts",
            "head_repository": {
              "full_name": "moonrockz/mission-control"
            },
            "pull_requests": []
          },
          {
            "id": 70011,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 1,
            "created_at": "2026-12-14T17:00:00Z",
            "run_started_at": "2026-12-14T17:00:00Z",
            "updated_at": "2026-12-14T17:15:00Z",
            "head_branch": "feat/parts",
            "head_repository": {
              "full_name": "moonrockz/mission-control"
            },
            "pull_requests": []
          }
        ]
      }
      """
    And a jobs page JSON for run 70010:
      """json
      {
        "total_count": 1,
        "jobs": [
          {
            "id": 700101,
            "name": "Test (native)",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    And a jobs page JSON for run 70011:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700111,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T17:00:01Z",
            "started_at": "2026-12-14T17:00:05Z",
            "completed_at": "2026-12-14T17:10:00Z",
            "runner_id": 2,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700112,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T17:00:01Z",
            "started_at": "2026-12-14T17:00:05Z",
            "completed_at": "2026-12-14T17:10:00Z",
            "runner_id": 3,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the failed job "Test (native)" has total 2, retry_recovered 0, terminal 2, unresolved 0 and starved 0
    And the failed jobs order is "Test (native)"

  Scenario: A different part that passed later does not recover a failed part
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70012,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 2,
            "created_at": "2026-12-14T16:00:00Z",
            "run_started_at": "2026-12-14T16:30:00Z",
            "updated_at": "2026-12-14T16:45:00Z",
            "head_branch": "feat/parts",
            "head_repository": {
              "full_name": "moonrockz/mission-control"
            },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70012 started at "2026-12-14T16:00:00Z"
    And a jobs page JSON for run 70012 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700121,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700122,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 2,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    And a jobs page JSON for run 70012 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700123,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:30:01Z",
            "started_at": "2026-12-14T16:30:05Z",
            "completed_at": "2026-12-14T16:40:00Z",
            "runner_id": 3,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700124,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:30:01Z",
            "started_at": "2026-12-14T16:30:05Z",
            "completed_at": "2026-12-14T16:40:00Z",
            "runner_id": 4,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the failed job "Test (native)" has total 2, retry_recovered 0, terminal 2, unresolved 0 and starved 0

  Scenario: A failed part that did not run again is not recovered by a different part
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70014,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "failure",
            "run_attempt": 2,
            "created_at": "2026-12-14T16:00:00Z",
            "run_started_at": "2026-12-14T16:30:00Z",
            "updated_at": "2026-12-14T16:45:00Z",
            "head_branch": "feat/parts",
            "head_repository": {
              "full_name": "moonrockz/mission-control"
            },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70014 started at "2026-12-14T16:00:00Z"
    And a jobs page JSON for run 70014 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700141,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700142,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 2,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    And a jobs page JSON for run 70014 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700143,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 3,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700144,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:30:01Z",
            "started_at": "2026-12-14T16:30:05Z",
            "completed_at": "2026-12-14T16:40:00Z",
            "runner_id": 4,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the failed job "Test (native)" has total 2, retry_recovered 0, terminal 2, unresolved 0 and starved 0

  Scenario: A failed part that passed later is recovered
    Given the script starts at "2026-12-14T19:00:00.000Z"
    And a runs page JSON:
      """json
      {
        "total_count": 1,
        "workflow_runs": [
          {
            "id": 70013,
            "event": "pull_request",
            "status": "completed",
            "conclusion": "success",
            "run_attempt": 2,
            "created_at": "2026-12-14T16:00:00Z",
            "run_started_at": "2026-12-14T16:30:00Z",
            "updated_at": "2026-12-14T16:45:00Z",
            "head_branch": "feat/parts",
            "head_repository": {
              "full_name": "moonrockz/mission-control"
            },
            "pull_requests": []
          }
        ]
      }
      """
    And attempt 1 of run 70013 started at "2026-12-14T16:00:00Z"
    And a jobs page JSON for run 70013 attempt 1:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700131,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "failure",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 1,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700132,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:00:01Z",
            "started_at": "2026-12-14T16:00:05Z",
            "completed_at": "2026-12-14T16:10:00Z",
            "runner_id": 2,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    And a jobs page JSON for run 70013 attempt 2:
      """json
      {
        "total_count": 2,
        "jobs": [
          {
            "id": 700133,
            "name": "Test (native) / suites",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:30:01Z",
            "started_at": "2026-12-14T16:30:05Z",
            "completed_at": "2026-12-14T16:40:00Z",
            "runner_id": 3,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          },
          {
            "id": 700134,
            "name": "Test (native) / modules",
            "status": "completed",
            "conclusion": "success",
            "created_at": "2026-12-14T16:30:01Z",
            "started_at": "2026-12-14T16:30:05Z",
            "completed_at": "2026-12-14T16:40:00Z",
            "runner_id": 4,
            "labels": [
              "ubuntu-latest"
            ],
            "steps": [
              {
                "name": "Test"
              }
            ]
          }
        ]
      }
      """
    When the script measures the data as JSON
    Then the exit code is 0
    And the failed job "Test (native)" has total 1, retry_recovered 1, terminal 0, unresolved 0 and starved 0
