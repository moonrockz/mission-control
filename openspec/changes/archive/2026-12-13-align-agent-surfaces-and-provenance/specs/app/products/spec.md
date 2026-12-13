## ADDED Requirements

### Requirement: Form assist composer parity
WHILE composing or reviewing Products Studio `Assist form`, the UI SHALL offer `Custom…` model entry with exact model-effort matching, enforce single submission in the reducer, display Claude Code and OpenAI brand marks, disclose retained structural label metadata, submit on `Enter`, `Control+Enter`, or `Command+Enter` outside IME composition, and route `Escape` through global dismissal priority across the panel and inline suggestion controls.

#### Scenario: Custom model entry and exact effort matching
- **WHEN** the selected read-only provider advertises suggested models and the user selects `Custom…` and types an unknown model ID or switches models or refreshes providers
- **THEN** default efforts apply only when no explicit model is selected, exact advertised efforts apply for matching model IDs, unknown custom model IDs offer no effort levels and clear prior effort overrides to default
- **AND** `Run Assist form` stays disabled when `Custom…` is active with a blank trimmed model ID

#### Scenario: Single submission across keyboard and pointer actions
- **WHEN** the user presses `Enter`, `Control+Enter`, or `Command+Enter` outside IME composition or triggers duplicate `SubmitAssistForm` dispatches before start completes
- **THEN** the reducer starts at most one request using the same readiness predicate as the controls
- **AND** `Enter` during IME composition, `Shift+Enter`, `Alt+Enter`, and key repeat do not submit

#### Scenario: Global-priority Escape dismissal and provider brand marks
- **WHEN** the user presses `Escape` from the prompt, custom model input, selector, review bar, inline suggestion control, or terminal notice while no higher-priority overlay is open and no Assist turn is starting or running
- **THEN** only the Assist panel closes, the unsaved product form draft remains intact, and focus returns to the Assist toggle
- **AND** pressing `Escape` during an active start or running turn preserves the cancel control
- **AND** Claude Code and OpenAI choices display their shared brand marks
