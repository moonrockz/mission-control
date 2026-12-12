# Story 1.2: List bookmarks

Status: done

## Story

As a reader,
I want to see my bookmarks with the newest first,
so that I find what I saved recently.

## Acceptance Criteria

1. Given I saved `Maps` before `News`, when I open my list, then I see `News` first and `Maps` second (FR3).

## Tasks / Subtasks

- [x] Add `GET /bookmarks`, sorted by `saved_at` with the newest first (AC: 1)
- [x] Add the list view (AC: 1)
- [x] Add a test with two bookmarks (AC: 1)

## Dev Notes

- The requirement is FR3 of the [PRD](../planning-artifacts/prd.md).

## Dev Agent Record

### Completion Notes List

- The list shows 500 bookmarks in 0.3 seconds (NFR1).

### File List

- src/bookmarks/service.ts
- src/web/list.tsx
