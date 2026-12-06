# Design

## Context

OpenSpec loads a schema from `openspec/schemas/<name>/`. Mission Control keeps its narrative Markdown workflow there. The tools release already publishes versioned GitHub assets with checksums and attestations.

## Goals / Non-Goals

**Goals:** Use the same Markdown schema in Mission Control and consumer repositories. Support OpenSpec 2.3 in project and consumer setup.

**Non-Goals:** Change the HTML install command, write consumer policy into the schema, or change archived designs.

## Decisions

### SCHEMA-1. Share the schema directory

Rename the project schema to `moonrockz-design`. Keep the artifact names, dependencies, and narrative instructions. Package the same files for consumers, so the release cannot be built from a second template copy. A consumer extracts the folder into `openspec/schemas/`, then selects it in its config. This uses OpenSpec's project-local schema mechanism and keeps the consumer in control of its config.

### DIST-1. Publish through the tools release

Add `moonrockz-design.zip` to the versioned tools release. Put the named schema folder, license, and notice in the ZIP. Include the ZIP in `checksums.txt` and build attestations. Validate the extracted schema in a separate project during release smoke checks. This gives consumers a platform-independent download and lets the existing release workflow verify and publish it.

### VER-1. Keep setup project-local

Pin OpenSpec 2.3.0 and regenerate skills with project scope and temporary global preferences. Extend the tools setup support table to 2.3.x. The tools command continues to accept the existing supported versions, including for HTML consumers.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A change still refers to the old schema name. | Update active change metadata for the renamed schema. Preserve archived files. |
| A consumer release contains an invalid schema. | Validate the ZIP after extraction, before release. |

## Migration Plan

Select `moonrockz-design` in the root config and active change metadata. For rollback, revert the config, schema directory name, and active metadata together. Consumers can retain the version they installed or select another schema for new changes.
