## ADDED Requirements

### Requirement: Explicit effort on new and resumed turns
WHEN a turn has an explicit supported effort, the Claude dialect SHALL emit `--effort` and its lowercase value and the Codex dialect SHALL emit `-c` and a `model_reasoning_effort` assignment before any resume subcommand. WHEN the effort is absent, each dialect SHALL omit that override.

#### Scenario: Claude with a model and effort
- **WHEN** Claude resumes a session with an explicit model and Medium effort
- **THEN** the arguments include that model, `--effort` and `medium`, retain the resume handle and preserve prompt delivery

#### Scenario: Codex effort on the initial and next turns
- **WHEN** Codex starts and resumes with High effort
- **THEN** both argument lists contain one `-c` and `model_reasoning_effort="high"` pair for effort before the prompt and before any `resume`

#### Scenario: Unchanged defaults
- **WHEN** a request specifies neither model nor effort
- **THEN** the dialect emits no model or effort override and preserves the existing permission and worktree arguments
