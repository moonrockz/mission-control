# Design

## Context

The bookmarks service stores each bookmark with its address, its title and its save time. The list reads the bookmarks in the order of the save time.

## Decisions

### Delete, do not hide

The service deletes the bookmark from the store. A hidden flag would keep data that the user asked to remove, and the list would need a filter on each read.

### Remove by address

The address is the key of a bookmark, because the service refuses a duplicate address. The remove operation takes the address and needs no second key.

## Risks / Trade-offs

- A removal cannot be undone. The control asks the user to confirm.
