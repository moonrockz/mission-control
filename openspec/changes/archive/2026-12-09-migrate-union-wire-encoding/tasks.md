# Tasks

## 1. Contract payload-carrying union codecs and README (`pkgs/contracts/app`)


- [x] 1.1 Add package-private wrapper-object union helpers (`union_variant`, `expect_union_object`, exact constructor name matcher) in `pkgs/contracts/app` and migrate `workspace.mbt` payload enums (`Position`, `UnavailableReason`, `ProjectWorkspaces`, `AddedTarget`); verify with `moon test -p moonrockz/mission-control-contracts/app` across all 4 targets.
- [x] 1.2 Migrate `bundles.mbt` payload enums (`BundleKind`, `BundleContainer`, `BundleLocation`, `BundleStatus`) and add wrapper-form `ToJson`/`FromJson` for `DiscoveryLimit`; verify with `moon test -p moonrockz/mission-control-contracts/app`.
- [x] 1.3 Migrate `sources.mbt` payload enums (`InTreeLocation`, `InTreeStatus`, `ResolvedMountStatus`, `MountRefusalReason`, `MountedSource`, `WorkspaceSource`, `SourceProblem`) and replace `#derive(ToJson, FromJson)` on `TreePathError` with a wrapper-object codec so `SourceProblem::DiscoveryLimitReached` uses `DiscoveryLimit::to_json` (removing `"limit_kind"`) and `MountRefusalReason::InvalidPath` delegates to `TreePathError::to_json`; verify with `moon test -p moonrockz/mission-control-contracts/app`.
- [x] 1.4 Migrate `intent.mbt` payload enums (`WireArtifactRole`, `WireIntentStatus`) and `activity.mbt` (`InstanceRuntimeState`, removing `"state"`); verify that ordinary `"kind"` data fields (`BundleSource.kind`, `WireRequirementDelta.kind`, `WireDictionaryConcept.kind`, `WireKnowledgeDocument.kind`, `WireIntentDiagnostic.kind`, `WireTermAuditFinding.kind`, `ResolvedMount.kind`, `RefusedMount.kind`) remain unchanged and `moon test -p moonrockz/mission-control-contracts/app` passes.
- [x] 1.5 Add unit round-trip and legacy-form refusal tests (for `"kind"`, `"state"`, and `"limit_kind"` payloads) for all 19 payload enums in `pkgs/contracts/app/app_test.mbt`, plus property-based round-trip laws in `tests/workspace-laws/`; verify both suites pass on `wasm`, `wasm-gc`, `js`, and `native`.
- [x] 1.6 Replace the legacy enum encoding paragraph in `pkgs/contracts/README.md` with the wrapper-object encoding rule and examples matching the union encoding rule in `CODING_STANDARDS.md`; verify `pkgs/contracts/README.md` has no remaining `"kind"` discriminator examples.

## 2. Unit-only enums, derived `suberror`s, and non-JSON boundary decoupling


- [x] 2.1 Migrate `Channel` in `pkgs/contracts/contract.mbt` and all 28 unit-only enums in `pkgs/contracts/app` (see [design.md — WIRE-1](design.md#wire-1-wrapper-object-json-grammar-and-shared-codec-helpers)) to exact MoonBit constructor names while keeping `Channel::name()` and `wire_name()`/`of_wire_name()` helpers intact for CLI, TOML, and DOM callers; verify with `moon test -p moonrockz/mission-control-contracts` and `moon test -p moonrockz/mission-control-contracts/app`.
- [x] 2.2 Replace `#derive(ToJson, FromJson)` on all remaining 19 `suberror` types in `pkgs/contracts/app` (`instance.mbt`, `project.mbt`, `workspace.mbt`, `sources.mbt`, `bundles.mbt`, and `comments.mbt`, which `main` added before the rebase) with wrapper-object `ToJson`/`FromJson` codecs (`{"Ctor": payload}` and `"NoWorkspace"`); verify with `moon test -p moonrockz/mission-control-contracts/app`.
- [x] 2.3 Decouple `pkgs/server/control.mbt`'s `surface_of` HTTP query parser from `Surface::from_json` (match `"browser"` and `"desktop"` directly) and update `apps/cli/settings/mounts.mbt` (`config show`) to emit config strings (`wire_name()`) for `role` and `access` instead of JSON constructor names; verify with `moon test -p moonrockz/mission-control-server`, `moon test -p moonrockz/mission-control-server/core`, and `moon test -p moonrockz/mission-control-cli/settings`.
- [x] 2.4 Add round-trip and legacy refusal tests (lower-case unit enum strings and derived `["Ctor", ...]` `suberror` arrays) for `Channel` in `pkgs/contracts/contract_wbtest.mbt` and all 28 unit-only enums and 20 `suberror` types in `pkgs/contracts/app/app_test.mbt`, and verify TOML config parsing tests (`mount_config_test.mbt`, `ui_config_test.mbt`) still accept kebab-case config values unchanged.
- [x] 2.5 Encode `AgentActionTargetKindDto` in `pkgs/contracts/app/agents_authoring.mbt` (added on `main` before the rebase) with its exact constructor names (`"WorkspaceKind"` and the six others) instead of the names without the `Kind` suffix, and test each name and the refusal of the old names in `pkgs/contracts/app/agents_test.mbt`; verify with `moon test -p moonrockz/mission-control-contracts/app`.

## 3. CLI JSONL codecs, versioned JSON Schemas, and draft-07 `oneOf` law checks


- [x] 3.1 Update `RecordType::version()` in `apps/cli/output/record.mbt` (`workspace` → `0.2.0`, `project` → `0.2.0`, `workspace.source` → `0.3.0`, `workspace.source.problem` → `0.3.0`), update `apps/cli/output/encode.mbt` to emit `"problem": wp.problem.to_json()` for `WorkspaceSourceProblem`, and update `apps/cli/output/decode.mbt` to decode `role`, `access`, `trust`, `location`, `refusal`, `problem`, `position`, and `folder` via `@json.from_json`; verify with `moon test -p moonrockz/mission-control-cli/output`.
- [x] 3.2 Add new draft-07 JSON Schema files `apps/cli/schemas/workspace/0.2.json`, `apps/cli/schemas/project/0.2.json`, `apps/cli/schemas/workspace.source/0.3.json`, and `apps/cli/schemas/workspace.source.problem/0.3.json`, keep all earlier `0.1.json` and `0.2.json` files unchanged, and update `apps/cli/schemas/README.md`; verify `git diff` shows zero edits to older schema files.
- [x] 3.3 Extend `schema_problems()` in `tests/cli-laws/schema_wbtest.mbt` to validate draft-07 `const`, `oneOf`, `additionalProperties`, `minProperties`, and `maxProperties`, and add tests verifying both that every generated record matches its new schema and that legacy `"kind"`/`"limit_kind"` payloads and older line versions (`0.1.0`/`0.2.0`) are rejected; verify with `moon test -p moonrockz/mission-control-tests/cli-laws`.
- [x] 3.4 Update `apps/cli/output/output_test.mbt` and `tests/cli-acceptance/` expectations for the bumped record versions and wrapper encodings, including decoder tests that refuse legacy discriminator-tagged records; verify with `moon test -p moonrockz/mission-control-tests/cli-acceptance`.

## 4. On-disk `server.json` wrapper migration (`pkgs/server/core`)


- [x] 4.1 Migrate `ServerRecord` and `StartFailure` in `pkgs/server/core/server_record.mbt` to wrapper form (`{"format":2,"record":{"Running":{...}}}` and `{"format":2,"record":{"Failed":{"at":...,"failure":...}}}`) with `record_format = 2`, a reader for the `"state"`/`"failure"` layout of format 1, and `NewerFormat` for a format above 2 (SRV-1); verify with `moon test -p moonrockz/mission-control-server/core`.
- [x] 4.2 Update `pkgs/server/core/access_test.mbt` and server tests for wrapper-form `server.json` round-trips, add tests that format 1 records are read, that each format refuses the layout of the other as `Damaged`, and that format 3 raises `NewerFormat`; verify with `moon test -p moonrockz/mission-control-server/core` and `moon test -p moonrockz/mission-control-server`.

## 5. Embedded web UI bundle, external-format annotations, and system integration


- [x] 5.1 Verify external-format doc comments name their external standard in `pkgs/okf/packs/rego_input.mbt` (OPA Rego policy input), `pkgs/rdf/jsonld.mbt` and `apps/web/state/mockup.mbt` (W3C JSON-LD 1.1), and `pkgs/rego/builtins/rand_uuid_template.mbt` (OPA Rego AST JSON); verify none of their output formats changed.
- [x] 5.2 Regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` (never edit by hand) and update any affected assertions in `apps/web/`, `pkgs/server/`, and `tests/workspace-acceptance/`; verify with `mise run validate` and `moon test`.
- [x] 5.3 Run `mise run format`, `mise run check`, `mise run test:browser`, and verify `apps/desktop-host` builds cleanly against the updated contracts and server; confirm zero warnings and zero stale-bundle errors.

## Workflow follow-up

- Review the implementation diff using the `code-review` skill against `CODING_STANDARDS.md` and `AGENTS.md`.
- Commit the breaking change with Conventional Commit type `feat(contracts)!:` in plain English, with no AI attribution and no `Co-Authored-By` lines.
- Archive the OpenSpec change after CI (`ci-ok`) passes and merge is approved.
