# Delta for bookmarks

## ADDED Requirements

### Requirement: Remove a bookmark

WHEN the user removes a bookmark, the bookmarks service SHALL delete that bookmark from the list.

#### Scenario: Remove one of two bookmarks

- **WHEN** the list has `Maps` and `News` and the user removes `Maps`
- **THEN** the list shows only `News`
