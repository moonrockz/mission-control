# Delta for okf/indexes

## MODIFIED Requirements

### Requirement: Index frontmatter rule
The library SHALL accept frontmatter only on the root index, to hold `okf_version`, `title`, `description`, `license`, `x-*` extension keys and profile-defined bundle keys. It SHALL report frontmatter on a sub-index.

#### Scenario: Sub-index with frontmatter
- **WHEN** `/tables/index.md` has a frontmatter block
- **THEN** the library reports that a sub-index has frontmatter

#### Scenario: Root index with v0.3 metadata
- **WHEN** `/index.md` has `okf_version: "0.3"`, `title: Acme finance`, `description: Finance metrics.` and `license: CC-BY-4.0`
- **THEN** the library accepts all four keys with no unknown-key warning

### Requirement: Index generation
WHEN a bundle has no `index.md`, or a caller asks for one, the library SHALL generate index content that groups the concepts of a directory by `type`, with one entry for each concept and a section for the subdirectories, while excluding non-concept Markdown files. WHEN the library regenerates the root `index.md` of a bundle that already has root frontmatter, it SHALL preserve that existing frontmatter block verbatim.

#### Scenario: Generated index
- **WHEN** a directory has two concepts of type `Metric`, one of type `BigQuery Table` and a `README.md` with no frontmatter
- **THEN** the generated index has a `Metric` section with two entries and a `BigQuery Table` section with one entry, and it omits `README.md`

#### Scenario: Root index keeps its version
- **WHEN** the library generates the root index of a bundle that declares `okf_version: "0.3"`
- **THEN** the generated root index keeps `okf_version: "0.3"`

#### Scenario: Root index keeps all existing frontmatter
- **WHEN** the library regenerates the root index of a bundle whose root `index.md` has `okf_version: "0.3"`, `title: Acme`, `license: CC-BY-4.0`, an `x-acme-team` key and a comment
- **THEN** the generated root index keeps the entire frontmatter block verbatim

### Requirement: Log model
The library SHALL parse a `log.md` body into dated sections, newest first, each with its date and its entries. It SHALL read the bold first word of an entry, such as `**Update**`, as the entry label when it is present, and it SHALL report a `log.md` file that starts with a frontmatter block as a conformance error.

#### Scenario: Log entries
- **WHEN** a log has `## 2026-10-20` with `* **Update**: Added revenue metric.`
- **THEN** the section dated `2026-10-20` has one entry with the label `Update` and the text `Added revenue metric.`

#### Scenario: Dates out of order
- **WHEN** a log has `## 2026-09-01` before `## 2026-10-20`
- **THEN** the library reports that the log is not newest first

#### Scenario: Log with frontmatter
- **WHEN** `/log.md` starts with a YAML frontmatter block
- **THEN** OKF v0.3 conformance reports a `log-has-frontmatter` error
