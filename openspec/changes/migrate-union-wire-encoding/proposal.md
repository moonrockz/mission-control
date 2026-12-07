# Proposal

## Why

Mission Control currently encodes discriminated unions in JSON as flat objects with a lower-case discriminator field such as `{"kind": "on_line", "line": "main", "revision": "..."}` or `{"state": "running", ...}`, and encodes unit enums as lower-case strings such as `"desktop"`. This conflicts with the union encoding rule in `CODING_STANDARDS.md`, which requires wrapper-object encoding using exact MoonBit constructor names (`{"OnLine": {"line": "main", "revision": "..."}}` and `"Archived"`) and forbids `"kind"` or `"type"` discriminator fields in union payloads. Because Mission Control is pre-1.0 (`0.8.0`), migrating every wire and JSONL union codec now establishes one consistent wire format before any 1.0 compatibility commitment begins.

## What Changes

- **BREAKING** (`feat(contracts)!:`): Migrate all hand-written discriminated union JSON codecs in `pkgs/contracts/app` (19 payload-carrying enums and 28 unit-only enums) and `pkgs/contracts` (1 unit-only enum: `Channel`) to the wrapper-object form from the union encoding rule in `CODING_STANDARDS.md`:
  - Encode a variant with a payload as a single-key JSON object whose key is the exact MoonBit constructor name and whose value is the payload (for example `{"OnLine": {"line": "main", "revision": "..."}}`).
  - Encode a variant without a payload as a JSON string equal to the exact MoonBit constructor name (for example `"Unversioned"`, `"Archived"`, `"Desktop"`).
  - Remove `"kind"`, `"state"`, and `"limit_kind"` discriminator fields from union payloads.
  - Refuse legacy discriminator-tagged and lower-case union forms on decode (clean pre-1.0 cutover with no dual-decode period on RPC or JSONL).
- **BREAKING**: Migrate `apps/cli/output` JSONL encoders, decoders, and published JSON Schemas to the wrapper form and bump affected record compatibility lines before 1.0.0:
  - `workspace`: `0.1.0` → `0.2.0` (`apps/cli/schemas/workspace/0.2.json`)
  - `workspace.source`: `0.2.0` → `0.3.0` (`apps/cli/schemas/workspace.source/0.3.json`)
  - `workspace.source.problem`: `0.2.0` → `0.3.0` (`apps/cli/schemas/workspace.source.problem/0.3.json`)
  - `project`: `0.1.0` → `0.2.0` (`apps/cli/schemas/project/0.2.json`, when unit-only enums change)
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
- Edits to `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md` (already updated on branch `t3/document-traits-scoring`).
- Changes to `apps/cli/output` `finding`, `rule`, and `doctor.check` records unless the owner decides in Open Questions to change CLI-specific string enums (`severity`, `subject`, `doctor.check.status`).

## Capabilities

### New Capabilities

<!-- None. This change updates wire encoding rules on existing capabilities. -->

### Modified Capabilities

- `contracts/commands`: Add the normative discriminated union JSON wire encoding rule (wrapper object with exact MoonBit constructor names, string for payloadless cases, no discriminator field, external-format exception rule, and refusal of legacy encodings) and update shared app command round-trip scenarios.
- `cli/jsonl-output`: Require wrapper-encoded union values in CLI JSONL records and bump the normative schema versions of affected records (`workspace/0.2`, `workspace.source/0.3`, `workspace.source.problem/0.3`, `project/0.2`) while keeping older schema files archived.

## Open Questions for the Owner

1. **Unit-only enums (`"desktop"` vs `"Desktop"`)**: Confirm whether enums whose cases all carry no payload (28 types in `pkgs/contracts/app` plus `Channel` in `pkgs/contracts`) change to exact MoonBit constructor names (`"Desktop"`, `"Present"`, `"Stable"`). This plan assumes **yes** and updates all 29 unit-only enums plus `project/0.2.json` and `workspace.source/0.3.json`; if **no**, those 29 codecs and `project/0.1.json` stay unchanged.
2. **Derived `suberror` JSON codecs in `pkgs/contracts/app` (18 types)**: MoonBit `#derive(ToJson, FromJson)` encodes `suberror` types as arrays (`["InvalidTreePath", {"text": "...", "rule": "..."}]`). Only `TreePathError` appears on the wire (inside `MountRefusalReason::InvalidPath`). Should all 18 derived `suberror` types migrate to wrapper-object codecs, should only `TreePathError` migrate while the other 17 drop unused `ToJson`/`FromJson`, or should derived `suberror` types stay out of scope? This plan migrates `TreePathError` (for clean composition inside `MountRefusalReason`) and asks whether to migrate or drop the other 17.
3. **On-disk `server.json` IPC file (`pkgs/server/core/server_record.mbt`)**: `ServerRecord` and `StartFailure` currently use `"format": 1` with `"state": "running"|"failed"` and `"failure": "port_in_use"|"bad_project_file"|"other"`. Should `server.json` migrate to `"format": 2` with wrapper form (while still reading format 1 so a newer CLI can detect an older running server per `app/server`), or stay at format 1 in this change? This plan includes format 2 with format 1 read support as an isolated task group so the owner can keep or defer it cleanly.
4. **CLI JSONL flattened record fields (`workspace.source`, `finding`, `rule`, `doctor.check`)**:
   - In `workspace.source`, `origin_kind`, `status`, and `bundle_kind` are flat columns designed for `jq` filtering (`cli/jsonl-output` Scenario `Bundle record`), whereas `location` and `refusal` are nested `@app` unions. This plan keeps the flat `workspace.source` columns and migrates nested union fields (`location`, `refusal`, `role`, `access`, `trust`) in `0.3.json`, while migrating `workspace.source.problem` to `{"workspace": ..., "problem": <SourceProblem>}` in `0.3.json`. Confirm if `workspace.source` should instead wrap the entire `WorkspaceSource` union.
   - Confirm that CLI-only string fields in `finding` (`severity`, flattened `subject` with required top-level `bundle`/`path`), `rule` (`severity`, `default_severity`), and `doctor.check` (`status`) remain lower-case CLI strings.

## Tracking

- Branch: `t3/union-encoding-migration`
- Commit convention: `feat(contracts)!:` (pre-1.0 breaking wire change)
- Beads (bd) issue IDs: to be assigned before apply.

## Impact

### Affected Published Modules

- `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`) — primary wire codec migration and `README.md` update.
- `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`, `pkgs/server/ui`) — control query parser decoupling, optional `server.json` format 2, regenerated `pkgs/server/ui/bundle.mbt`.
- `moonrockz/mission-control-web` (`apps/web`) — uses `@app` codecs directly (0 hand-written union decoders); bundle rebuilt and tests verified.
- `moonrockz/mission-control-cli` (`apps/cli/output`, `apps/cli/schemas`, `apps/cli/settings`, `apps/cli/command`) — JSONL record encoding/decoding, new schema versions, `config show` decoupling.

### Other Affected Workspace Members

- `apps/desktop-host` (unlisted native binary in GitHub Releases, shares workspace version) — uses `@app` and `@server` codecs directly (0 hand-written decoders); recompiled against updated contracts and server.
- `tests/` (`tests/cli-laws`, `tests/workspace-laws`, `tests/workspace-acceptance`, `tests/cli-acceptance`, `tests/server-*`) — updated laws, schema validator `oneOf` support, and legacy-form refusal tests.
