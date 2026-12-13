Feature: Independent permissions on a worktree
  Scenario: Observation alone never authorizes disclosure
    Given a pinned file rule and a permitted worktree
    When the folder permission is revoked before a file arrives
    Then no check is reserved
    When observation resumes without disclosure permission
    Then the check is refused before the provider receives data
    When the worker may disclose the next file
    Then only the new check runs once
