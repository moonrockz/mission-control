# bookmarks Specification

## Purpose

Let a user keep a list of web addresses as bookmarks, so that the user can open them again later.

## Requirements

### Requirement: Save a bookmark

WHEN the user saves a web address with a title, the bookmarks service SHALL store a bookmark with that address and that title.

#### Scenario: New address

- **WHEN** the user saves `https://example.org/maps` with the title `Maps`
- **THEN** the bookmark list has a bookmark with that address and that title

### Requirement: Refuse a duplicate bookmark

IF the user saves a web address that a bookmark already has, THEN the bookmarks service SHALL keep the existing bookmark and report the duplicate.

#### Scenario: Same address again

- **WHEN** the user saves `https://example.org/maps` a second time with the title `Map site`
- **THEN** the bookmark list has one bookmark for that address, with the title `Maps`
- **AND** the user sees that the address is already a bookmark

### Requirement: List bookmarks

WHEN the user opens the bookmark list, the bookmarks service SHALL show the bookmarks in the order of their save time, with the newest first.

#### Scenario: Two bookmarks

- **WHEN** the user saved `Maps` before `News` and opens the bookmark list
- **THEN** the list shows `News` first and `Maps` second
