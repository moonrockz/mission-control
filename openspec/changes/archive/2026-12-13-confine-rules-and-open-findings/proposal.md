# Proposal

## Why

A workspace with one knowledge bundle reports unrelated repository Markdown as stray files. People who inspect a finding cannot always open the file to check it.

## What Changes

- Give built-in and custom rules target and exclusion settings. Show the effective settings and their origin in Rules.
- Limit this repository's stray reports to governed folders. Keep current defaults for projects without settings.
- Open files from Findings and Problems through the same controls. Show other workspace text in a read-only reader.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli/configuration` adds scope settings and checks permits.
- `okf/validation` selects subjects for each rule.
- `cli/kb-validate` applies the same selection in the terminal.
- `app/problems` applies the plan and opens workspace text.
- `app/rule-views` explains scope and opens findings.
- `contracts/commands` carries scope details and reads workspace text.

## Tracking

Track implementation in this change's task list.

## Impact

The affected modules are `moonrockz/okf`, `moonrockz/mission-control-contracts`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-server` and `moonrockz/mission-control-web`. Update project configuration, guides, tests and the embedded web app. File editing, new rule languages and changes to bundle discovery are out of scope.
