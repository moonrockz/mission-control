# Store bookmarks keyed by address

## Context

The service must never keep the same address twice.

## Decision

The address is the primary key of the bookmark store. The store refuses a second row for the same address, and the service reports the duplicate.

## Consequences

- The check for a duplicate needs no extra read.
- A user cannot keep two titles for one address.
