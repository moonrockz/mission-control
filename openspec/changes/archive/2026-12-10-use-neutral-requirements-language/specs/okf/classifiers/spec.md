# Spec Delta

## MODIFIED Requirements

### Requirement: Facts from metadata
The library SHALL give, as facts about the full resource of a document, one fact for the type of the document, one fact for each tag, and one fact for each value of each other field of its metadata. The metadata of a document SHALL be its frontmatter or, for a document without a frontmatter block, the fields that a profile derives.

#### Scenario: Document with frontmatter and spec delta without frontmatter
- **WHEN** the document `decisions/0001-gates.md` has the frontmatter `type: Decision` and `status: accepted`, and the requirements specification `openspec/changes/add-thing/specs/app/gates/spec.md` has no frontmatter block and the OpenSpec profile derives the type `Requirements Specification` and the field `baseline: proposed` from its path
- **THEN** the full resource of the first document has the facts `type: Decision` and `status: accepted`, and the full resource of the requirements specification has the facts `type: Requirements Specification` and `baseline: proposed`

### Requirement: Fact origin of metadata
The library SHALL give each fact from the frontmatter of a document the origin of the resource itself. The library SHALL give each fact from a field that a profile derives the built-in origin.

#### Scenario: Type in the frontmatter
- **WHEN** a document has the frontmatter `type: Decision`
- **THEN** the fact `type: Decision` about the full resource has the origin of the resource itself

#### Scenario: Type from the path
- **WHEN** a requirements specification has no frontmatter, and the OpenSpec profile derives the type `Requirements Specification` from its path
- **THEN** the fact `type: Requirements Specification` about the full resource has the built-in origin
