# Story 1.3: Remove a bookmark

Status: in-progress

## Story

As a reader,
I want to remove a bookmark,
so that my list holds only pages that I still want.

## Acceptance Criteria

1. Given my list has `Maps` and `News`, when I remove `Maps`, then my list shows only `News` (FR4).

## Tasks / Subtasks

- [x] Add `DELETE /bookmarks/{address}` (AC: 1)
- [x] Add a unit test that removes one of two bookmarks (AC: 1)
- [ ] Add a remove control with a confirmation to each row of the list view (AC: 1)
- [ ] Add an end-to-end test that removes a bookmark from the list (AC: 1)

## Dev Notes

- The requirement is FR4 of the [PRD](../planning-artifacts/prd.md).

## Dev Agent Record

### Completion Notes List

### File List

- src/bookmarks/service.ts
