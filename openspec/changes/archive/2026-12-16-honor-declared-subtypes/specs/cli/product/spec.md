# Spec Delta

## ADDED Requirements

### Requirement: Exact type in the product list
WHERE a listed resource has a declared subtype, the command `mission-control product list` SHALL show the label of the exact type in the column `KIND`. The JSONL record of the resource SHALL have the built-in kind, and the IRI and the label of the exact type.

#### Scenario: Enterprise suite in the list
- **WHEN** a user runs `mission-control product list` in a workspace with a document of the type `Enterprise Suite`
- **THEN** the row of that document shows `Enterprise Suite`

#### Scenario: Declared capability
- **WHEN** a user lists a capability of the declared type `Regulated Capability` as a table and as JSONL
- **THEN** the table shows `Regulated Capability`, and the record has the built-in kind and the exact type

#### Scenario: Built-in types in JSONL
- **WHEN** a user runs the command with `--format jsonl` in a workspace with no declared types
- **THEN** the records are the same as before this change
