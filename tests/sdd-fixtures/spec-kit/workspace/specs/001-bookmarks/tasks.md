# Tasks: Bookmarks

**Input**: Design documents from `/specs/001-bookmarks/`
**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [data-model.md](data-model.md)

## Phase 1: Setup

- [X] T001 Create the project structure of plan.md

## Phase 2: Foundational

- [X] T002 Create the `bookmarks` table with `address` as the primary key in src/bookmarks/store.ts

## Phase 3: User Story 1 - Save a bookmark (Priority: P1)

- [X] T003 [P] [US1] Test a new address and a duplicate address in tests/bookmarks.test.ts
- [X] T004 [US1] Add the save operation in src/bookmarks/service.ts

## Phase 4: User Story 2 - List bookmarks (Priority: P2)

- [X] T005 [P] [US2] Test the newest-first order in tests/bookmarks.test.ts
- [X] T006 [US2] Add the list operation in src/bookmarks/service.ts

## Phase 5: Polish

- [X] T007 [P] Measure the list of 500 bookmarks against SC-002
