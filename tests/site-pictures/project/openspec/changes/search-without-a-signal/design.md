# Design

## Context

The app saves each manual that an engineer opens. The search asks only the server.

## Decisions

### SRCH-1. Search the copy on the device

The app keeps a small index beside the saved manuals. Without a signal, the search reads this index. The result shows when the copy was saved.

## Risks

The index uses space on the device. The app removes the oldest manuals first.
