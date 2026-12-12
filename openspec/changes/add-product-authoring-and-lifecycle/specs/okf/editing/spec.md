# Spec Delta

## ADDED Requirements

### Requirement: Markdown heading section upsert
The library SHALL replace the body of a named ATX Markdown heading section at a given heading level (`1` through `6`) outside fenced code blocks, or SHALL append the section at the end of the document when it does not exist, while keeping frontmatter, line endings, and every byte outside that section unchanged.

#### Scenario: Replace an existing section while preserving surrounding prose
- **WHEN** a caller runs `upsert_section` for level `2` heading `Charter` on a CRLF document that contains frontmatter, a `# Title`, an existing `## Charter` section, and a `## Notes` section
- **THEN** the edit replaces only the lines from `## Charter` up to `## Notes`, preserves CRLF line endings, preserves frontmatter and `## Notes` byte-for-byte, and returns `changed = true`

#### Scenario: Ignore matching heading inside a fenced code block
- **WHEN** a document contains `## Charter` inside a 4-backtick fenced Markdown code block (including an inner 3-backtick fence) and a caller runs `upsert_section` for level `2` heading `Charter`
- **THEN** the edit leaves the fenced code block untouched and appends a new `## Charter` section at the end of the body

#### Scenario: Unchanged section reports no change
- **WHEN** a caller runs `upsert_section` with content identical to the existing section
- **THEN** the edit returns the exact input text and `changed = false`

#### Scenario: Out-of-range heading level is refused
- **WHEN** a caller constructs a `HeadingLevel` with `0` or `7`
- **THEN** the constructor raises a typed `EditError`

### Requirement: Structured YAML mapping list values
The library SHALL construct a `RawYaml` block sequence of mappings (`RawYaml::mapping_list`) with each scalar encoded via `yaml_scalar` and every continuation line indented so structured frontmatter lists such as `connections` stay inside their key and cannot inject top-level keys.

#### Scenario: Connections block encodes multiline and special values safely
- **WHEN** a caller formats a mapping list entry whose `description` contains a colon and a line break and passes it to `set_raw_keys` on a CRLF document
- **THEN** every continuation line uses CRLF line endings with no trailing space after `:`, `description` is quoted with escaped line breaks, re-applying the same edit returns `changed = false`, and re-parsing the frontmatter produces the exact original mapping values without adding top-level keys
