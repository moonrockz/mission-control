# Proposal

## Why

Mission Control currently encodes discriminated unions in JSON as flat objects with a lower-case discriminator field such as `{"kind": "on_line", "line": "main", "revision": "..."}` or `{"state": "running", ...}`, and encodes unit enums as lower-case strings such as `"desktop"`. This conflicts with the union encoding rule in `CODING_STANDARDS.md`, which requires wrapper-object encoding using exact MoonBit constructor names (`{"OnLine": {"line": "main", "revision": "..."}}` and `"Archived"`) and forbids `"kind"` or `"type"` discriminator fields in union payloads. Because Mission Control is pre-1.0, migrating every wire and JSONL union codec now establishes one consistent wire format before any 1.0 compatibility commitment begins.

## What Changes

- **BREAKING** (`feat(contracts)!:`): Migrate all discriminated union JSON codecs in `pkgs/contracts/app` (19 payload-carrying enums, 28 unit-only enums, and 20 `suberror` types (18 at first, and `CommentIdError` and `ResourceIdError`, which `main` added before the rebase) currently using MoonBit's derived array format) and `pkgs/contracts` (1 unit-only enum: `Channel`) to the wrapper-object form from the union encoding rule in `CODING_STANDARDS.md`:
  - Encode a variant with a payload as a single-key JSON object whose key is the exact MoonBit constructor name and whose value is the payload (for example `{"OnLine": {"line": "main", "revision": "..."}}`, `{"BelowZero": "-1"}`).
  - Encode a variant without a payload as a JSON string equal to the exact MoonBit constructor name (for example `"Unversioned"`, `"Archived"`, `"Desktop"`, `"NoWorkspace"`).
  - Remove `"kind"`, `"state"`, and `"limit_kind"` discriminator fields from union payloads, and replace derived `["Ctor", ...]` arrays on `suberror` types with wrapper objects.
  - Refuse legacy discriminator-tagged, lower-case, and derived-array union forms on decode (clean pre-1.0 cutover with no dual-decode period).
- **BREAKING**: Encode `AgentActionTargetKindDto` (`pkgs/contracts/app/agents_authoring.mbt`, added on `main` after this change was first written) with its exact constructor names, such as `"WorkspaceKind"`, instead of `"Workspace"`.
- **BREAKING**: Migrate `pkgs/server/core/server_record.mbt` (`ServerRecord` and `StartFailure` in `server.json`) to wrapper form as `"format": 2`. The new version still reads format 1, so it can find and stop a server that an older version started; an older version reports the newer format without waiting for its 10-second limit.
- **BREAKING**: Migrate `apps/cli/output` JSONL encoders, decoders, and published JSON Schemas to the wrapper form and bump affected record compatibility lines before 1.0.0:
  - `workspace`: `0.1.0` → `0.2.0` (`apps/cli/schemas/workspace/0.2.json`)
  - `workspace.source`: `0.2.0` → `0.3.0` (`apps/cli/schemas/workspace.source/0.3.json`, keeping flat `origin_kind`, `status`, `bundle_kind`, `okf_version`, and `container` columns while migrating embedded `location`, `refusal`, `role`, `access`, and `trust`)
  - `workspace.source.problem`: `0.2.0` → `0.3.0` (`apps/cli/schemas/workspace.source.problem/0.3.json`, encoding `"problem"` in wrapper form without top-level `"kind"` or `"limit_kind"`)
  - `project`: `0.1.0` → `0.2.0` (`apps/cli/schemas/project/0.2.json`)
  - Retain all earlier schema files (`0.1.json`, `0.2.json`) unchanged for readers of older lines.
- Decouple non-JSON string parsers from enum JSON codecs where they were accidentally coupled:
  - `pkgs/server/control.mbt`: parse the HTTP query parameter `?surface=browser|desktop` directly instead of calling `Surface::from_json`.
  - Keep TOML/YAML configuration helpers (`SourceRole`, `SourceAccess`, `DockSlot`, `NavPanelPlacement`) and `apps/cli/settings/mounts.mbt` (`config show`) decoupled from JSON constructor-name codecs so user-authored config files do not change.
- Rebuild the embedded web UI bundle (`pkgs/server/ui/bundle.mbt`) with `mise run web:bundle` so the server and web UI ship in lockstep inside one binary.
- Update `pkgs/contracts/README.md` to replace the old enum encoding paragraph with the wrapper-object rule.
- Add property-based round-trip laws, legacy-form refusal tests, and draft-07 `oneOf` JSON Schema validation in `tests/cli-laws/schema_wbtest.mbt`.

### Out of Scope

- Ordinary non-union data fields named `"kind"` (such as `BundleSource.kind`, `WireRequirementDelta.kind`, `WireDictionaryConcept.kind`, `WireKnowledgeDocument.kind`, `WireIntentDiagnostic.kind`, `WireTermAuditFinding.kind`, `ResolvedMount.kind`, `RefusedMount.kind`). The field name `"kind"` stays; only the value changes where its type is a migrated enum.
- User-authored TOML and YAML configuration files (`mission-control.toml`, `mission-control.local.toml`, `projects.toml`), including `workspace.mounts.<name>.kind`, `role`, `access`, `[ui] nav_panel`, and `[ui.panels]`.
- External formats governed by external standards or user-authored policies:
  - `pkgs/okf/packs/rego_input.mbt` (OPA Rego policy input read by user-written Rego rules)
  - `pkgs/rdf/jsonld.mbt` and `apps/web/state/mockup.mbt` (`ConceptCard::to_json_ld`, W3C JSON-LD 1.1)
  - `pkgs/rego/builtins/rand_uuid_template.mbt` (OPA Rego AST JSON format)
- Edits to `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md` (the union encoding rule is already on `main`).
- Changes to `apps/cli/output` `finding`, `rule`, and `doctor.check` records, which keep their lower-case CLI strings (`severity`, `status`) and flat `subject`/`bundle`/`path` layout.

## Capabilities

### New Capabilities

<!-- None. This change updates wire encoding rules on existing capabilities. -->

### Modified Capabilities

- `contracts/commands`: Add the normative discriminated union JSON wire encoding rule (wrapper object with exact MoonBit constructor names, string for payloadless cases, no discriminator field, external-format exception rule, and refusal of legacy encodings) and update shared app command round-trip scenarios.
- `cli/jsonl-output`: Require wrapper-encoded union values in CLI JSONL records and bump the normative schema versions of affected records (`workspace/0.2`, `workspace.source/0.3`, `workspace.source.problem/0.3`, `project/0.2`) while keeping older schema files archived.

## Tracking

- Issue: #129
- Branch: `feat/union-wrapper-encoding` (rebased from `t3/union-encoding-migration` on 2026-12-09)
- Commit convention: `feat(contracts)!:` (pre-1.0 breaking wire change)

## Impact

### Affected Published Modules

- `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`) — primary wire codec migration (payload enums, unit-only enums, and `suberror` codecs) and `README.md` update.
- `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`, `pkgs/server/ui`) — control query parser decoupling, `server.json` wrapper-form migration (`format: 2`, with a reader for format 1), regenerated `pkgs/server/ui/bundle.mbt`.
- `moonrockz/mission-control-web` (`apps/web`) — uses `@app` codecs directly (0 hand-written union decoders); bundle rebuilt and tests verified.
- `moonrockz/mission-control-cli` (`apps/cli/output`, `apps/cli/schemas`, `apps/cli/settings`, `apps/cli/command`) — JSONL record encoding/decoding, new schema versions, `config show` decoupling.

### Other Affected Workspace Members

- `apps/desktop-host` (unlisted native binary in GitHub Releases, shares workspace version) — uses `@app` and `@server` codecs directly (0 hand-written decoders); recompiled against updated contracts and server.
- `tests/` (`tests/cli-laws`, `tests/workspace-laws`, `tests/workspace-acceptance`, `tests/cli-acceptance`, `tests/server-*`) — updated laws, schema validator `oneOf` support, and legacy-form refusal tests.
