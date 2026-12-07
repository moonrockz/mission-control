# Spec Delta

## MODIFIED Requirements

### Requirement: Edit plans
The library SHALL combine several edits to several documents into one plan that a caller can show as a dry run or apply through a document store. The plan SHALL have a change that replaces the bytes of a binary file that exists, with the bytes before and the bytes after the change. The library SHALL leave out of a plan a replacement whose bytes before and after are equal. The library SHALL show a replacement in a dry run as an update with the two sizes in bytes.

#### Scenario: Add a concept
- **WHEN** a caller plans to add a concept
- **THEN** the plan contains the new concept file, the index entry and the log entry, and nothing is written before the caller applies it

#### Scenario: Replace a binary file
- **WHEN** a caller plans new bytes for `out/handbook.docx`, which exists with different bytes
- **THEN** the plan has one replacement for `out/handbook.docx`, and the dry run has the line `update out/handbook.docx (binary, 1780 bytes to 2048 bytes)` for sizes of 1780 and 2048 bytes

#### Scenario: Replacement with equal bytes
- **WHEN** a caller plans a replacement whose bytes after the change are equal to the bytes before the change
- **THEN** the plan is empty

#### Scenario: Two replacements of one file
- **WHEN** a caller makes one plan from two replacements of the same path
- **THEN** the plan has one replacement with the bytes before of the first and the bytes after of the second

#### Scenario: Apply a replacement
- **WHEN** a caller applies a plan with one replacement through a document store
- **THEN** the store receives one write of the new bytes to that path
