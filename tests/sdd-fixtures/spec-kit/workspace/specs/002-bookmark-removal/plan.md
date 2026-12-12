# Implementation Plan: Bookmark Removal

**Branch**: `002-bookmark-removal` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/002-bookmark-removal/spec.md`

## Summary

Add a remove operation, keyed by the address, and a remove control on each row of the list.

## Technical Context

**Language/Version**: TypeScript 5
**Storage**: SQLite, the store of 001-bookmarks
**Testing**: Vitest and Playwright
**Project Type**: web service

## Constitution Check

- I. Small Service: one new operation, which User Story 1 asks for. Pass.
- III. Data Belongs to the User: the operation deletes the row. Pass.

## Project Structure

### Documentation (this feature)

```text
specs/002-bookmark-removal/
  plan.md
  spec.md
  tasks.md
```

### Source Code (repository root)

```text
src/
  bookmarks/
    service.ts
  web/
    list.tsx
```

## Complexity Tracking

No violations.
