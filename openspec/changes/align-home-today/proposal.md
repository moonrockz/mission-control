# Proposal

## Why

Today puts four large totals and repository controls ahead of the work. Selecting an assignment moves the details above the list and makes it hard to compare items.

## What Changes

- Put the perspective question and a short health summary under the Home tabs. Add a shared Home scope selector and a Home perspective picker in Account.
- Show one selected action beside its details. Connect the supplied product, capability, component and document links and give the action one clear next step.
- Keep tracked runs, parked runs, recent events, discovery and refresh information below the actions. Stack the columns on small screens.
- Give the Home canvas the space of the redundant list column. Keep one tab row, a shared project scope, the Account picker and the global tools.
- Distinguish ready work, link the summary to runs and guide each perspective to the relevant reported resource.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/home` covers scope, perspective, summary, selection and navigation.
- `app/ui` covers the Home exception to the primary sidebar and narrow sheet.
- `app/command-palette` covers Find and the availability of sidebar commands.

## Tracking

Use the tasks of `align-home-today` and the approved Today example in `review-html-designs`.

## Impact

The change affects `moonrockz/mission-control-web` and the embedded bundle in `moonrockz/mission-control-server`, web tests, the guide and screenshots. It leaves the review decision protocol, source configuration, permissions, the wire format and other strip views out of scope.
