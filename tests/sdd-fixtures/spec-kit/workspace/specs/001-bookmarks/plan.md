# Implementation Plan: Bookmarks

**Branch**: `001-bookmarks` | **Date**: 2026-11-04 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/001-bookmarks/spec.md`

## Summary

A small service stores bookmarks keyed by address and lists them newest first. See the [data model](data-model.md).

## Technical Context

**Language/Version**: TypeScript 5
**Primary Dependencies**: none
**Storage**: SQLite
**Testing**: Vitest
**Target Platform**: Linux server
**Project Type**: web service
**Performance Goals**: 500 bookmarks listed in under one second
**Constraints**: none
**Scale/Scope**: one list for each reader

## Constitution Check

- I. Small Service: two operations, one store. Pass.
- II. Test First: each requirement has a test task before its code task. Pass.
- III. Data Belongs to the User: no hidden copies. Pass.

## Project Structure

### Documentation (this feature)

```text
specs/001-bookmarks/
  plan.md
  spec.md
  data-model.md
  tasks.md
```

### Source Code (repository root)

```text
src/
  bookmarks/
    service.ts
    store.ts
tests/
  bookmarks.test.ts
```

**Structure Decision**: one service package and one test folder.

## Complexity Tracking

No violations.
