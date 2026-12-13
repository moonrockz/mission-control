## ADDED Requirements

### Requirement: Rich session replies
WHEN an assistant turn finishes, the web UI SHALL render its answer in Sessions and the drawer with the shared Markdown preview, without frontmatter, with highlighted code, wrap and copy controls and themed diagrams with zoom and full-screen controls.

#### Scenario: Streaming a diagram
- **WHEN** an active or cancelling answer contains a partial Mermaid fence
- **THEN** the source stays readable without a diagram error
- **AND** a completed valid diagram renders after the turn finishes

#### Scenario: Reading a reply
- **WHEN** a completed reply starts with a horizontal rule and includes a table and fenced code
- **THEN** the rule and table render and the code can be copied and wrapped without widening the drawer

### Requirement: Keyboard composition
WHEN a user presses Enter, Control+Enter or Command+Enter in an enabled valid composer outside IME composition, the web UI SHALL submit once using the send action and advertise the shortcuts on that control.

#### Scenario: Multiline follow-up
- **WHEN** a user presses Shift+Enter or confirms IME composition with Enter
- **THEN** the browser handles the key without sending

#### Scenario: Dismiss a selector
- **WHEN** Escape is pressed with a composer menu open
- **THEN** the menu closes and the draft remains intact
