# Feature Specification: Bookmark Removal

**Feature Branch**: `002-bookmark-removal`
**Created**: 2026-12-01
**Status**: Draft
**Input**: User description: "Let me remove a bookmark that I no longer want."

## User Scenarios & Testing

### User Story 1 - Remove a bookmark (Priority: P1)

A reader removes a bookmark, so that the list holds only pages that the reader still wants.

**Why this priority**: It is the only story of this feature.

**Independent Test**: Save two addresses, remove one, and check the list.

**Acceptance Scenarios**:

1. **Given** the list has `Maps` and `News`, **When** the reader removes `Maps`, **Then** the list shows only `News`.

### Edge Cases

- The reader removes an address that is not in the list: the service reports that no bookmark has it.

## Requirements

### Functional Requirements

- **FR-001**: WHEN the user removes a bookmark, the bookmarks service SHALL delete that bookmark from the list.

## Success Criteria

### Measurable Outcomes

- **SC-001**: A removed bookmark is not in the list on the next load.

## Assumptions

- This feature extends the service of [001-bookmarks](../001-bookmarks/spec.md).
