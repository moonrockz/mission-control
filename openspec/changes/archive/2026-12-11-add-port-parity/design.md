# Design

## Context

See [proposal.md](proposal.md) for motivation. Waves A and B (`tools-v0.3.0` and `tools-v0.4.0`) established the modular layout in `apps/tools`:

1. `apps/tools/commands/table.mbt` is the single command table driving help output, CLI usage errors, and one-way skill-to-table command verification in `apps/tools/factory_bundle/skill_text_wbtest.mbt`.
2. `apps/tools/converge/` + `apps/tools/converge/git/` establish the pure-core / thin-shell package split inside `apps/tools`, while `apps/tools/factory_env.mbt` already implements `parse_git_local_env_vars` and `filter_git_local_env` (which currently live in the root `apps/tools` package and cannot be imported by a sub-package without extraction).
3. `apps/openspec-ext/host/guard.mbt` already provides symlink-refusing path inspection (`@fs.kind(follow_symlink=false)`).
4. `apps/tools/moon.mod` already depends on `moonbit-community/yaml@0.0.10`, `moonbitlang/async@0.22.10`, and `moonrockz/openspec-ext@0.15.0`.
5. Real consumer grounding (`moonrockz/eventing-scala/PORTING.md`): ports `moonrockz/eventing` (`v0.5.0`, commit `1b9a565a75929469951b1a0e41ad7e5273023b37`, 24 flat OpenSpec capabilities plus `openspec/specs/.gitkeep`) using a gitignored local clone in `.dev/ref/eventing` and statuses `not started`, `in progress`, `ported`, `partial`, and `out of scope`, plus wave and module metadata.

## Goals / Non-Goals

**Goals:**
- Provide a pure, deterministic domain core (`apps/tools/port`) with zero I/O that parses `openspec/port.yaml`, validates capability coverage, target specs, and source spec drift, computes parity counts, and renders canonical text and JSON reports.
- Provide a thin, cross-platform Git and filesystem shell (`apps/tools/port/git`) with strict symlink rejection, repository-relative manifest containment, `--no-replace-objects`, stripped `GIT_*` local env vars, root verification on `--source`, and zero network calls.
- Make `port status` work offline with no source clone, and `port check --source <path> [--compare <rev>]` verify source pin coverage and detect upstream spec drift in both local dev and CI workflows.
- Keep `moonrockz/openspec-ext` and all other main-family workspace modules completely unchanged.

**Non-Goals:**
- Recording port transitions in the factory situation ledger (`pkgs/factory`); `openspec/port.yaml` is version-controlled in Git and serves as the single machine-checked source of truth for the pin, capability map, and parity status.
- Cloning or fetching remote Git repositories from `port check`.
- Generating or editing `openspec/port.yaml` or `PORTING.md`.
- Diffing individual EARS requirements inside `spec.md`.

## Decisions

### Architecture and data flow

```mermaid
flowchart LR
  subgraph Shell["Imperative shell (apps/tools/port/git + apps/tools/port_cli.mbt)"]
    FS["Target repo FS\n(openspec/port.yaml +\nopenspec/specs/<target>/spec.md)"]
    GIT["Source repo Git\n(git --no-replace-objects:\nrev-parse, cat-file, ls-tree -z,\nmerge-base, diff --name-only -z)"]
  end

  subgraph Core["Pure functional core (apps/tools/port)"]
    PARSE["parse_manifest()\nYAML -> PortManifest"]
    EVAL["evaluate_status() /\nevaluate_check()"]
    RENDER["render_text() /\nrender_json()"]
  end

  FS -->|"raw YAML + target spec presence"| PARSE
  PARSE --> EVAL
  GIT -->|"pinned caps + compared caps + changed paths"| EVAL
  EVAL --> RENDER
```

### PRT-1. Port manifest format (`openspec/port.yaml`), single source of truth, and domain types

**Decision:** Place the pure core in `apps/tools/port/` (`supported_targets = "wasm+native"` in `apps/tools/port/moon.pkg`, matching `apps/tools/converge` and `tests/factory-converge-laws/moon.pkg` because `scripts/test.mbtx` requires explicit `supported_targets` in every restricted `moon.pkg`).

**Single source of truth (`openspec/port.yaml` vs `PORTING.md`, closes P2-1):**
To prevent dual hand-maintained capability tables in consumer repositories like `moonrockz/eventing-scala`, `format: 1` includes optional `wave` (non-empty string) and `modules` (non-empty list of non-empty strings) metadata fields on each capability entry. When adopting `tools-v0.5.0`, the consumer moves its pin and capability map table into `openspec/port.yaml` as the single source of truth, and updates `PORTING.md` and `.agents/skills/porting/SKILL.md` so `PORTING.md` holds only prose, Owner decisions, and parity rules pointing to `openspec/port.yaml`.

**Target cardinality (closes P3-7):**
In `format: 1`, each entry maps one `source` capability to at most one `target` capability (`target` is required for `ported` and `partial`, optional for `not-started`, `in-progress`, and `out-of-scope`). Multiple `source` capabilities MAY share the same `target` capability (many-to-one consolidation is permitted). One-to-many splits can be documented in `note` or addressed in a future `format: 2`.

**Strict YAML scalar parsing (closes P3-1):**
`moonbit-community/yaml@0.0.10` parses unquoted `1.0`, `007`, `true`, or `null` as non-string YAML scalars (losing original text). Every string field (`repository`, `tag`, `commit`, `source`, `target`, `status`, `note`, `wave`, `modules[]`) MUST be a `Yaml::String`; any non-string scalar raises a typed `ManifestError::ExpectedString(field~)` whose message advises quoting the value (for example, `"1.0"`).

**Core domain types (all immutable with smart constructors; no primitive obsession):**
- `PortFormat` — accepts only YAML integer `1`.
- `SourceRepository` — non-empty trimmed string with no ASCII control characters or newlines.
- `SourceTag` — non-empty trimmed string with no whitespace or control characters.
- `CommitSha` — 40- or 64-character lowercase hexadecimal string (`[0-9a-f]{40}` or `[0-9a-f]{64}`), rejecting branch names, short SHAs, and uppercase hex so pins are immutable and canonical.
- `CapabilityId` — normalized repository-relative OpenSpec capability path under `openspec/specs/` (for example, `event-primitives` or `tooling/software-factory`), rejecting empty strings, leading/trailing `/`, empty segments, `.` / `..`, `\`, `:`, NUL, and control characters.
- `NonEmptyNote` — non-empty trimmed string required when status is `partial` or `out-of-scope`.
- `WaveLabel` / `ModuleName` — non-empty trimmed strings without control characters or newlines.
- `ParityStatus` — discriminated union encoding exact per-status invariants by construction:
  - `NotStarted(target~ : CapabilityId?, note~ : String?)`
  - `InProgress(target~ : CapabilityId?, note~ : String?)`
  - `Ported(target~ : CapabilityId, note~ : String?)`
  - `Partial(target~ : CapabilityId, note~ : NonEmptyNote)`
  - `OutOfScope(target~ : CapabilityId?, note~ : NonEmptyNote)`
- `ManifestPath` — safe repository-relative path (default `openspec/port.yaml`) rejecting absolute paths, drive prefixes, `\`, `:`, `.` / `..` segments, and `.git` metadata paths.

Unknown keys at top level, under `source`, or inside any `capabilities` item raise `ManifestError::UnknownKey(section~, key~)`. Duplicate `source` entries raise `ManifestError::DuplicateCapability(CapabilityId)`. Duplicate keys inside one YAML mapping are already rejected by `moonbit-community/yaml@0.0.10`.

### PRT-2. Capability discovery, target validation, and set-based drift detection

**Decision (closes P2-4 and P3-6):**
- **Source capability discovery:** Given a commit SHA, parse NUL-delimited output of `git --no-replace-objects ls-tree -r -z --name-only <commit> -- openspec/specs` into a sorted unique set of `CapabilityId`s for every path matching `openspec/specs/<capability>/spec.md`. Files directly under `openspec/specs/` (such as `openspec/specs/.gitkeep`) are ignored.
- **Coverage check:**
  - Every capability in `pinned_caps` absent from `PortManifest.capabilities` produces `PortProblem::UnmappedSourceCapability(CapabilityId)`.
  - Every `source` capability in `PortManifest.capabilities` absent from `pinned_caps` produces `PortProblem::UnknownSourceCapability(CapabilityId)`.
- **Target spec check (both `port status` and `port check`):**
  - For every entry with `Ported(target~, ..)` or `Partial(target~, ..)`, the shell checks whether `openspec/specs/<target>/spec.md` exists as a regular non-symlink file inside `--repo`.
  - A missing file produces `PortProblem::MissingTargetSpec(source~, target~)`.
  - A symlink on the manifest path, any parent segment inside `--repo`, or a checked target spec raises a typed `PortReadError::Symlink(path)` and aborts before producing a passing report.
- **Unambiguous two-set drift detection (`--compare REV`):**
  1. Resolve `REV` to `compare_commit` via `git --no-replace-objects rev-parse --verify --end-of-options <rev>^{commit}`.
  2. Enforce descendant ordering via `git --no-replace-objects merge-base --is-ancestor <pinned_commit> <compare_commit>`. If exit code is non-zero, fail with `PortReadError::CompareNotDescendant(rev~, commit~)` (exit 1) so older or unrelated commits never invert `added`/`deleted`.
  3. If `compare_commit == pinned_commit`, report zero drift and emit an informational note (`compare_equals_pin: true` in report metadata / text note) telling the user that `--compare` resolved to the pinned commit itself and to pass an upstream branch ref (for example, `origin/main` after fetching) to detect newer specs (closes P1).
  4. Otherwise, discover `compared_caps` at `compare_commit` with `ls-tree -r -z --name-only` and collect changed paths with `git --no-replace-objects -c core.quotePath=false -c diff.renames=false -c diff.relative=false -c diff.ignoreSubmodules=none diff --name-only --no-renames -z <pinned_commit> <compare_commit> -- openspec/specs`.
  5. For each changed path under `openspec/specs/`, strip `openspec/specs/` and find the **longest matching capability** `cap` in `pinned_caps ∪ compared_caps` where the remaining path starts with `<cap>/`. Ignore changed paths that match no capability in `pinned_caps ∪ compared_caps` (such as `.gitkeep` or folders without `spec.md` at either commit).
  6. For each matched capability `cap` (deduplicated and sorted by `CapabilityId`), assign `DriftKind` purely from membership in the two capability sets:
     - `Added` if `cap ∉ pinned_caps` (and `cap ∈ compared_caps`);
     - `Deleted` if `cap ∉ compared_caps` (and `cap ∈ pinned_caps`);
     - `Modified` if `cap ∈ pinned_caps` and `cap ∈ compared_caps`.
  7. Each `DriftEntry(cap, kind)` appears in `report.drift` and emits `PortProblem::SourceDrift(capability=cap, change=kind)`, making `ok = false` and exit code `1`.

### GIT-1. Isolated Git execution and shared local-env stripping (`apps/tools/git_env`, `apps/tools/port/git`)

**Decision (closes P2-2, P2-3, P3-2):**
`apps/tools/converge/git` intentionally inherits caller `GIT_DIR` so hooks work on the caller's repo, whereas `apps/tools/factory_env.mbt` (in root `apps/tools`) already has `parse_git_local_env_vars` and `filter_git_local_env` using `git rev-parse --local-env-vars`. To avoid a package cycle or copy-paste:
- Extract `parse_git_local_env_vars` and `filter_git_local_env` into a small shared sub-package `apps/tools/git_env/` (`supported_targets = "wasm+native"`) imported by both root `apps/tools` (for ledger commands) and `apps/tools/port/git`.
- In `apps/tools/port/git` (`supported_targets = "wasm+native"`):
  - Resolve `git` strictly from absolute `PATH` entries via `@host.resolve_executable_with` (on Windows, `git.exe` only).
  - Query `git rev-parse --local-env-vars` once (or strip the standard `GIT_*` local env vars via `git_env::filter_git_local_env`) and set `GIT_ATTR_NOSYSTEM=1` and `GIT_CONFIG_NOSYSTEM=1` so caller hook variables like `GIT_DIR` / `GIT_WORK_TREE` never redirect `--source` reads.
  - Verify `--source` is the root of a Git repository by running `git --no-replace-objects rev-parse --show-prefix` inside `--source` and rejecting non-empty output (closes P3-2).
  - Pass `--no-replace-objects` before the subcommand on EVERY Git call so `git replace` refs cannot spoof `source.commit` (closes P2-3).
  - Pass `-c core.quotePath=false -c diff.renames=false -c diff.relative=false -c diff.ignoreSubmodules=none`, `--end-of-options`, and `-z` on `ls-tree` / `diff`.
  - Reuse symlink inspection semantics (`@fs.kind(path, follow_symlink=false)`, checking every segment inside `--repo` just like `apps/openspec-ext/host/guard.mbt`) for manifest and target-spec reads.
  - Never invoke `git fetch`, `git clone`, `git pull`, or any network command.

### CLI-1. Top-level `port` command group and exact JSON contract

**Decision (closes P2-5):** Add `Section::Port` to `apps/tools/commands/table.mbt` with three rows:
- `port help`
- `port status` (`[--repo PATH] [--manifest PATH] [--json]`)
- `port check` (`[--source PATH] [--compare REV] [--repo PATH] [--manifest PATH] [--json]`) — `--source PATH` is required at parse time (missing `--source` raises `MissingRequiredOption("--source")`, exit 2).

**Exact JSON contract (`--json`):**
- Keys in fixed order: `tool`, `version`, `command` (`"port status"` or `"port check"`), `repository`, `manifest`, `ok`, `source` (`{"repository", "tag", "commit"}` where `tag` is string or `null`), `compare` (`{"ref", "commit", "equals_pin"}` or `null`), `counts` (`{"total", "ported", "partial", "in_progress", "not_started", "out_of_scope"}`), `capabilities` (sorted by `source`, each `{"source", "target", "status", "wave", "modules", "note"}`), `drift` (sorted by `capability`, each `{"capability", "change"}`), `problems` (sorted by `code` ascending then `capability` ascending, each `{"code", "capability", "message"}`).
- Exact `problems[].code` strings:
  - `missing-target-spec`
  - `source-drift`
  - `unknown-source-capability`
  - `unmapped-source-capability`
- On any error that prevents constructing a valid `PortReport` (file I/O error, manifest YAML/schema error, symlink refusal, or Git read/ancestor error), `--json` writes **nothing** to stdout, prints `mission-control-tools port: <error>` to stderr, and exits `1` (matching `factory converge`).

### DIC-1. Domain language terms

**Decision:** Add four terms to `.mission-control/dictionary/software-factory.ttl` via `moon run -q apps/cli -- dictionary add`:
- `Port manifest`: A committed YAML file at `openspec/port.yaml` that records the pinned source repository, capability map, and parity status of a port campaign.
- `Source pin`: The upstream source repository, optional tag, and immutable commit SHA recorded in a port manifest.
- `Capability parity`: The mapping and status (`not-started`, `in-progress`, `ported`, `partial`, or `out-of-scope`) of one source OpenSpec capability in a port target repository.
- `Source drift`: Any addition, modification, or deletion of files under `openspec/specs/` in the source repository between the source pin and a newer revision.

Update `tests/cli-acceptance/project_dictionary_wbtest.mbt` for the 4 new terms (22 terms, 4 flows).

### TST-1. Verification strategy

- **Unit tests (`apps/tools/port`, `apps/tools/port/git`, `apps/tools/git_env`, `apps/tools`):** Cover every manifest validation rule on both sides of every limit (including `tag: 1.0` vs `tag: "1.0"`, optional `wave`/`modules`), two-set longest-prefix drift resolution (`a/design.md`, nested `storage` + `storage/jsonl`, non-capability files), isolated child env stripping caller `GIT_DIR`, CLI argument parsing and exit code 2 rejections, and exact JSON key order / problem codes / sort order (including empty stdout on schema error with `--json`).
- **Property-based laws (`tests/port-parity-laws/`, `supported_targets = "wasm+native"`):** Verify count conservation, manifest entry order-independence, drift kind determined solely by `(in_pinned, in_compared)` set membership, zero-drift idempotence, unmapped-capability failure completeness, and JSON key-order / problem-sort stability.
- **Real-Git acceptance tests (`tests/port-parity-acceptance/`, `supported_targets = "wasm+native"`):** Exercise real temporary source and target Git repositories (cleaned up with `@server.remove_tree`): passing at pin, nested capabilities, unmapped capability, unknown mapped capability, missing target spec, symlinked manifest and target spec refusal, `--source` subdirectory rejection, `git replace` resistance (`--no-replace-objects`), `--compare` equal to pin (informational note, exit 0), `--compare` older/unrelated commit rejection, source drift (`added`, `modified`, `deleted`), code-only source commit with zero drift, caller `GIT_DIR` + repo Git config isolation, and `--json` output (including empty stdout on schema/Git error).
- **Consumer skill test (`apps/tools/factory_bundle/skill_text_wbtest.mbt`, closes P3-5):** Add a white-box assertion that `mission-control/SKILL.md` names `mission-control-tools port status` and `mission-control-tools port check --source <path>` alongside the existing skill-to-table check.
- **Real-binary smoke check (`scripts/smoke-tools.mbtx`):** Verify `port status` and `port check --source ... [--compare <branch>]` against the built native binary with no `moon`/`moonx` on `PATH` on Linux, macOS, and Windows.

## Review Record

- **Adversarial review:** Claude Opus 5.5 (High), revision `a8f28fc4`, verdict **holds with conditions** (1 P1, 5 P2, 7 P3).
- **Corrections applied in this revision:**
  - **P1:** Added CI dual-checkout workflow (`actions/checkout` for upstream source with `fetch-depth: 0` into `.dev/ref/eventing` + `port check --source .dev/ref/eventing --compare origin/main`) to Migration Plan, README, and consumer skill; documented `--compare` must name an upstream tip rather than a pin-checked-out `HEAD`; added explicit equal-commit informational note and acceptance scenario.
  - **P2-1:** Added optional `wave` and `modules` fields to `format: 1` and settled `openspec/port.yaml` as the single source of truth (Migration Plan updates `PORTING.md` and `.agents/skills/porting/SKILL.md` to defer to `openspec/port.yaml` instead of keeping two capability tables).
  - **P2-2:** Corrected Context and `GIT-1`; added Task 2.0 to extract `parse_git_local_env_vars` / `filter_git_local_env` from `apps/tools/factory_env.mbt` into shared `apps/tools/git_env/`.
  - **P2-3:** Required `--no-replace-objects` on every Git call in spec and `GIT-1`, plus a `git replace` acceptance test in Task 4.1.
  - **P2-4:** Replaced the contradictory diff-status collapse rule with the unambiguous two-set (`pinned_caps`, `compared_caps`) longest-prefix drift algorithm in spec, `PRT-2`, unit tests, and property laws.
  - **P2-5:** Specified empty-stdout / stderr / exit-1 behavior for manifest schema errors under `--json`, listed the exact four `problems[].code` strings, and fixed the problem sort key to `(code, capability)`.
  - **P3-1 to P3-7:** Required quoted YAML string scalars with `tag: 1.0` vs `"1.0"` tests; required `--source` to be the Git repo root (`--show-prefix == ""` + `-c diff.relative=false`); specified `supported_targets = "wasm+native"` in every new `moon.pkg`; fixed Task 5.2's exact `user-docs-quality` command; added a positive white-box test for `port` commands in `skill_text_wbtest.mbt`; required `git merge-base --is-ancestor` on `--compare`; documented many-to-one target cardinality in `PRT-1`.

- **Code review:** Claude Opus 5.5 (High), revision `578f16fe`, verdict **approve** (0 P0, 0 P1, 2 non-blocking P2, P3 polish).
- **Code-review polish applied before Wave C squash:**
  - **P2-1:** Strengthened `tests/port-parity-laws/laws_wbtest.mbt` drift law with an independent longest-prefix two-set reference oracle so empty-return and shortest-match bugs fail the law.
  - **P2-2:** Fixed `apps/tools/README.md` section ordering so the `openspec` command table stays outside `### port command group`.
  - **P3:** Added `--compare` coverage inside the poisoned-Git-config acceptance test, added commit/ref context to source-tree parse and unknown `--compare` errors in `apps/tools/port/git/reader.mbt`, narrowed `Source drift` definition in `software-factory.ttl` to capability files, and recorded the symlink TOCTOU note below.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Temporary Git fixtures on Windows fail to delete read-only `.git/objects/` files under `@fs.rmdir`. | Put real-Git tests in `tests/port-parity-acceptance/` and clean up temporary repos with `@server.remove_tree`, matching `tests/factory-converge-acceptance/`. |
| Caller Git hook environment (`GIT_DIR`, `GIT_WORK_TREE`), repo Git config, or `git replace` refs could distort `ls-tree` or `diff`. | Strip all local `GIT_*` env vars via shared `apps/tools/git_env/`, set `GIT_ATTR_NOSYSTEM=1` and `GIT_CONFIG_NOSYSTEM=1`, pass `--no-replace-objects` and `-c` overrides with `-z`, and test each vector in `tests/port-parity-acceptance/`. |
| `--compare` or `--manifest` could be abused for Git flag injection or path traversal outside `--repo`. | Reject `--compare` starting with `-` at parse time, pass `--end-of-options`, parse `--manifest` as a safe repo-relative `ManifestPath`, and refuse symlinks on every path segment inside `--repo`. Known residual risk: a concurrent symlink swap between `@fs.kind(follow_symlink=false)` and `@fs.read_file` (same TOCTOU window as `apps/openspec-ext/host/guard.mbt`) is accepted for read-only manifest checks. |
| In a local dev clone checked out at the pinned commit, `--compare HEAD` would silently report zero drift. | Emit an explicit informational note when `compare_commit == pinned_commit`, document `--compare origin/main` (after fetch) in README and `mission-control` skill, and run dual-checkout drift detection in consumer CI. |
| Adding `port` commands to `mission-control/SKILL.md` must stay synchronized with `apps/tools/commands/table.mbt` and `user-docs-quality >= 80`. | `skill_text_wbtest.mbt` checks both skill -> table and presence of `port status` / `port check --source <path>`; run `user-docs-quality` before squash. |

## Migration Plan

1. Implement `add-port-parity` on `campaign/consumer-factory-c/integration`, pass code review, `Strict` gate, and 5-platform `release-tools.yml` dry run, then archive and bump `apps/tools` to `0.5.0`.
2. Merging the Wave C PR into `main` publishes `tools-v0.5.0`.
3. In `moonrockz/eventing-scala`:
   - Commit `openspec/port.yaml` (`format: 1`, pinning `moonrockz/eventing` at `1b9a565a75929469951b1a0e41ad7e5273023b37`, mapping all 24 capabilities with `wave` and `modules`).
   - Update `PORTING.md` and `.agents/skills/porting/SKILL.md` so `openspec/port.yaml` is the single source of truth for the pin, capability map, and status (retiring the duplicate Markdown capability table while keeping Owner decisions and parity rules in `PORTING.md`).
   - Add a CI check step in `.github/workflows/ci.yml` that checks out `moonrockz/eventing` with `fetch-depth: 0` into `.dev/ref/eventing` and runs `mission-control-tools port check --source .dev/ref/eventing --compare origin/main` (and add a local `port:status` / `port:check` mise task).
4. Rollback: removing `openspec/port.yaml` or pinning `mission-control-tools` back to `0.4.0` reverts with zero impact on OpenSpec or factory bundles.
