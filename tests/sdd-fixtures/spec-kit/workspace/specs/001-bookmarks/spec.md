# Feature Specification: Bookmarks

**Feature Branch**: `001-bookmarks`
**Created**: 2026-11-03
**Status**: Draft
**Input**: User description: "Let me save pages as bookmarks and see them newest first."

## User Scenarios & Testing

### User Story 1 - Save a bookmark (Priority: P1)

A reader saves the address of a page with a title, to open the page again later.

**Why this priority**: Without a save there is no list.

**Independent Test**: Save one address and check that the list has it.

**Acceptance Scenarios**:

1. **Given** the address is not in the list, **When** the reader saves it with a title, **Then** the list has a bookmark with that address and that title.
2. **Given** the address is already in the list, **When** the reader saves it again, **Then** the list keeps the first bookmark and the reader sees that the address is already a bookmark.

### User Story 2 - List bookmarks (Priority: P2)

A reader sees the bookmarks with the newest first.

**Why this priority**: The list is useful only after a save works.

**Independent Test**: Save two addresses and check their order.

**Acceptance Scenarios**:

1. **Given** the reader saved `Maps` before `News`, **When** the reader opens the list, **Then** the list shows `News` first and `Maps` second.

### Edge Cases

- A title is empty: the service stores the address as the title.

## Requirements

### Functional Requirements

- **FR-001**: WHEN the user saves a web address with a title, the bookmarks service SHALL store a bookmark with that address and that title.
- **FR-002**: IF the user saves a web address that a bookmark already has, THEN the bookmarks service SHALL keep the existing bookmark and report the duplicate.
- **FR-003**: WHEN the user opens the bookmark list, the bookmarks service SHALL show the bookmarks in the order of their save time, with the newest first.

### Key Entities

- **Bookmark**: an address, a title and a save time. The address is unique.

## Success Criteria

### Measurable Outcomes

- **SC-001**: A reader saves a bookmark in under five seconds.
- **SC-002**: The list shows 500 bookmarks in under one second.

## Assumptions

- Each reader has one list.
