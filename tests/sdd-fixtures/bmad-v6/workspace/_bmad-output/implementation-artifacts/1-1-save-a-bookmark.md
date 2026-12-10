# Story 1.1: Save a bookmark

Status: done

## Story

As a reader,
I want to save the address of a page with a title,
so that I can open the page again later.

## Acceptance Criteria

1. Given the address is not in my list, when I save it with a title, then my list has a bookmark with that address and that title (FR1).
2. Given the address is already in my list, when I save it again, then my list keeps the first bookmark and I see that the address is already a bookmark (FR2).

## Tasks / Subtasks

- [x] Add the `bookmarks` table with the address as its primary key (AC: 1, 2)
- [x] Add `POST /bookmarks` (AC: 1, 2)
  - [x] Return a duplicate result when the address exists
- [x] Add unit tests for a new address and a duplicate address (AC: 1, 2)

## Dev Notes

- The requirements are FR1 and FR2 of the [PRD](../planning-artifacts/prd.md).
- The store refuses a duplicate address; see [architecture](../planning-artifacts/architecture.md).

## Dev Agent Record

### Completion Notes List

- Both acceptance criteria pass in the unit tests.

### File List

- src/bookmarks/store.ts
- src/bookmarks/service.ts
