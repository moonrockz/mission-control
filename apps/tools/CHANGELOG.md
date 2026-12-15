# Changelog of mission-control-tools

The tools CLI has its own version and its own tags (`tools-vX.Y.Z`). A section `## [X.Y.Z] - YYYY-MM-DD`
with its highlights written releases that version when it reaches main (see `apps/tools/README.md`).

## [Unreleased]

## [0.7.0] - 2026-12-15

Expanded the managed factory bundle to ship the `performance-auditor` and `performance-reviewer` skills
alongside intent-scoped verification and CI failure-observation guidance, moved the shared factory bundle
and `.gitattributes` LF checks into `apps/openspec-ext/factory_bundle` for `mission-control setup` and
`doctor --fix`, and aligned `apps/tools` with Mission Control `0.18.0`.

- Added the `performance-auditor` and `performance-reviewer` skills (`0–100`, `A–F` graded rubric) and
  per-agent wrappers to the managed `factory` bundle (`#215`).
- Updated the managed `test-director` and `delivery-manager` skills with delivery-intent-scoped
  verification (`#208`), browser verification scope (`#225`), and CI failure/retry-cost observation.
- Extracted `apps/openspec-ext/factory_bundle` with `.gitattributes` LF-override validation so
  `mission-control-tools factory install`/`check` and `mission-control setup`/`doctor --fix` share one
  managed bundle and install policy (`#229`).
- Updated the embedded `mission-control` consumer skill, fixture locks, and workspace module dependencies
  for `0.7.0` / Mission Control `0.18.0`.

## [0.6.0] - 2026-12-13

Added the `mission-control-tools standards` command group for installing and verifying locked shared
standards bundles across repositories and languages without running package scripts, and added
expiring exception commands to `mission-control-tools factory`.

- `standards inspect DIR` reads a standards bundle manifest (`standards.json`), reports its exact
  `publisher/name@version`, declared exports (`Vocabulary`, `Rules`, `Rubric`, `Workflow`, `Rego`,
  `Provider`, `Skill`, `Documentation`), and deterministic SHA-256 content digest.
- `standards install [--selection DIR]` and `standards update --selection DIR` resolve dependency
  graphs from local directories (selection format 1) and packaged releases (selection format 2:
  pinned Git commits/tags, GitHub release assets, ZIP, tar.gz, npm tarballs, and Maven JARs) with
  size, entry, path-containment, and checksum verification, offline repeat installs, and atomic
  rollback on failed updates without executing package scripts.
- `standards check` verifies `.mission-control/standards.lock.json` and every locked bundle
  snapshot offline while preserving local repository vocabulary and edits.
- `factory record-exception` and `factory invalidate-exception` record, expire, and revoke scoped
  exceptions in the event-sourced situation ledger with `--now` evaluation and `.config/factory-owners.json`
  authorization.
- Updated the embedded `mission-control` consumer skill and `apps/tools/README.md` for `0.6.0`.

## [0.5.0] - 2026-12-11

Added the `mission-control-tools port` command group (`port help`, `port status`, `port check`) for
tracking cross-language port campaigns through a committed `openspec/port.yaml` (`format: 1`) manifest.

- `openspec/port.yaml` pins the upstream `source` repository, optional `tag`, and immutable 40- or
  64-character hex `commit` SHA alongside per-capability parity status (`not-started`, `in-progress`,
  `ported`, `partial`, `out-of-scope`), optional `target`, `note`, `wave`, and `modules`. Strict YAML
  string checks reject unquoted non-string scalars such as `tag: 1.0`.
- `port status` validates `openspec/port.yaml` and verifies non-symlink `openspec/specs/<target>/spec.md`
  files for `ported` and `partial` entries offline without needing a source checkout.
- `port check --source <path> [--compare <ref>]` verifies complete source capability coverage at the
  pinned commit and detects upstream spec drift (`added`, `modified`, `deleted`) against descendant
  revisions using isolated Git execution (`--no-replace-objects`, stripped local `GIT_*` env vars,
  deterministic `-c` overrides, and zero network calls).
- `--json` emits one compact JSON line with fixed key order and canonical problem codes
  (`missing-target-spec`, `source-drift`, `unknown-source-capability`, `unmapped-source-capability`),
  printing nothing to stdout on pre-report schema, I/O, symlink, or Git errors.
- Updated the `mission-control` consumer skill and `apps/tools/README.md` with `port` commands,
  manifest schema, and a CI dual-checkout drift example.

## [0.4.0] - 2026-12-11

The factory bundle now ships all six software-factory skills (`mission-control`, `test-director`,
`code-review`, `adversarial-review`, `delivery-manager`, and `domain-language`), selectable language
profiles via `--profile moonbit|scala3-sbt-kyo|custom`, and a managed `SOFTWARE_FACTORY.template.md`
skeleton so repositories in any language can install and verify the full factory without MoonBit.

- `factory install` adds `--profile moonbit|scala3-sbt-kyo|custom`, storing `"profile": ["<id>"]` in
  `.config/factory.lock.json` (backward-compatible with `0.3.0` snapshot and cross-version bundle checks).
  Fresh installs and first upgrades from `0.3.0` require `--profile` once (while preserving recorded
  `--agents`); later installs keep both selections automatically.
- Built-in profiles map all 14 standard command roles, targets, suite invariants, formatting rules, and
  language review items (`moonbit` for MoonBit/`mise` and `scala3-sbt-kyo` for Scala 3/sbt 2/`kyo-test`/`scalafmt`/Kyo).
  `--profile custom` omits `.agents/factory/profile.md` (retiring it if switching from a named profile)
  so consumers can author their own profile using the documented six-section format.
- `factory install` writes `.agents/factory/SOFTWARE_FACTORY.template.md` as a managed reference skeleton
  while leaving `SOFTWARE_FACTORY.md` and optional `.agents/factory/local.md` unlocked and consumer-owned.
- Updated the `mission-control` consumer skill for `--profile`, all six factory skills, `.agents/factory/`
  paths, `mission-control dictionary` (`>= 0.15.0`), `mission-control run list`, `mission-control doctor`,
  switching an edited `profile.md` to `--profile custom`, and updated `.gitattributes` lines.
- Additive `SelectionRule::single` API in `moonrockz/openspec-ext` (`apps/openspec-ext/bundle`) enforces
  single-value cardinality and same-version presence on `profile` while preserving `0.3.0` lock
  compatibility.

## [0.3.0] - 2026-12-10

`openspec install --schema moonrockz-design` installs the Markdown design schema that Mission Control
uses, with a lock that names it. This replaces the manual steps of `moonrockz-design.zip` as the first
choice. The new `factory install` and `factory check` commands install and check the portable skills
of the software factory and the wrappers of the agent tools that you select. The new
`factory converge` command reports, from Git only, whether a branch moves toward delivery without a
MoonBit toolchain.

- `openspec install` takes `--schema html-design` or `--schema moonrockz-design`. Without the option, it
  keeps the schema of the lock, then the schema of `openspec/config.yaml`, then `html-design`. It refuses
  a change of the installed schema. `check` and `setup` check the schema of the lock.
- The `html-design` lock and messages do not change, except that a new install refuses a lock key that
  the binary does not know.
- `factory install --agents LIST` writes the canonical skills under `.agents/skills/`, a wrapper for each
  selected agent tool, and `.config/factory.lock.json`. The first install needs `--agents`; a later
  install keeps the selection of the lock. `factory check` compares the files with the lock, and
  `--bundle` also compares them with the binary. `factory help` lists the bundle verbs, the ledger
  subcommands, and the factory checks in separate sections.
- The factory bundle ships the `mission-control` consumer skill (`.agents/skills/mission-control/SKILL.md`
  and its per-agent wrappers). It covers the `mission-control-tools` and `mission-control` commands,
  managed files and `.gitattributes` rules, OpenSpec setup, release-tagged links to `SOFTWARE_FACTORY.md`
  and `docs/guides/factory-ledger.md`, and consumer-first rule precedence, with no MoonBit commands.
- `factory converge` reports commits, requirement and delivery lines, work after the last delivery
  commit, and the tasks of each changed OpenSpec change, naming each exceeded budget and exiting with 1.
  `--json` gives the same facts as one JSON line. The first line of the text report is
  `factory converge: base <ref>`; the draft check printed `delivery-convergence: base <ref>`. An option
  that comes two times is now a usage error.
- A file that differs only by CRLF line endings gets the new `line-endings` problem, with the
  `.gitattributes` line to add, in place of drift.
- Each install and check refuses a symbolic link on a managed path, a path that it cannot inspect, and a
  lock key that is not a path in the repository, before it reads or writes a file through it.
- `check --bundle` of a lock of a different tool version reports the tool version first and then only
  the problems of the snapshot check.
- `version --json` adds `"bundles": ["html-design", "moonrockz-design", "factory"]`.

## [0.2.0] - 2026-12-10

The tools CLI has a new `factory` command group. It records the reviews, findings, evidence and
situations of a change in an event-sourced ledger, on an orphan `factory-ledger` branch by default. See
`docs/guides/factory-ledger.md`.

The `html-design` bundle and `moonrockz-design.zip` guide authors in choosing state, sequence, data
flow, and BPMN diagrams. Designs explain the behavior in prose and link figures to the text they
support.

The README now shows the `[tool_alias]` form of the mise entry first. The plain key hides a main
`mission-control` CLI that comes from the same repository.

## [0.1.4] - 2026-12-04

The tools release includes `moonrockz-design.zip`, the shared Markdown design schema that Mission Control
uses. It is a standalone download for any OpenSpec project. The release includes its checksum and
build provenance attestation. The tools setup command also supports OpenSpec 2.3.x.

## [0.1.3] - 2026-11-25

`openspec setup` now works in repositories that pin OpenSpec 2.2. Before, it accepted only 1.14.3 and
1.16.x. OpenSpec 2.2.0 was tested with the managed `html-design` files. The managed files and
`openspec check` do not change.

- `openspec setup` accepts OpenSpec 1.14.3, each 1.16 patch release (1.16.x) and each 2.2 patch release
  (2.2.x). Other versions get `Setup requires OpenSpec 1.14.3, 1.16.x or 2.2.x`.
- For OpenSpec 2, setup runs `openspec init --scope project`, so the skills stay in the repository and
  are not installed in your home directory. For OpenSpec 1 the command does not change.
- With OpenSpec 2.2, setup writes the OpenSpec 2 skill layout: one copy of each skill in
  `.agents/skills/`, links in `.claude/skills/` and `.grok/skills/`, and the `openspec` router skill.
  OpenSpec removes the copies it generated in `.cursor/`, `.gemini/`, `.github/` and `.opencode/`.
  Commit the new layout.
- Move the consumer mise pins to OpenSpec 2.2.0 and tools 0.1.3, then run
  `mission-control-tools openspec install`, `mise run openspec:setup` and `mise run openspec:verify`.

## [0.1.2] - 2026-11-09

The shared html-design bundle now guides authors through a concrete user or system journey. A running
example connects the constraints, choices and reasons, with diagrams and failure/recovery paths where
they help the reader. Small changes stay brief, and requirements and scenarios remain precise.

- Proposal, spec and design instructions and templates include the narrative guidance. New capability
  examples stay under Purpose so they survive archive. Existing designs are not rewritten.
- Managed snapshots use LF checkouts on Windows, preserving the hashes recorded by the installer.
- Move the consumer mise pin to 0.1.2, then run `mission-control-tools openspec install` and the bundle
  check. CLI commands, supported OpenSpec versions and lock format 2 stay the same.

## [0.1.1] - 2026-11-07

`openspec setup` now works in repositories that pin OpenSpec 1.16. Before, it accepted only 1.14.3,
so `mise run openspec:setup` stopped in finos/morphir-gleam (1.16.1) and finos/morphir-scala (1.16.0).
OpenSpec 1.16.0 and 1.16.1 were tested with the managed `html-design` files. The managed files and
`openspec check` do not change. After you move the mise entry to 0.1.1, run
`mission-control-tools openspec install`, so that the lock records 0.1.1 and `check --bundle` passes.

- `openspec setup` accepts OpenSpec 1.14.3 and each 1.16 patch release (1.16.x). Other versions get
  `Setup requires OpenSpec 1.14.3 or 1.16.x`.

## [0.1.0] - 2026-11-07

The first release of `mission-control-tools`. It carries the shared OpenSpec commands, so a consumer
pins one checksummed binary with mise and no longer compiles its own copy of `scripts/openspec-ext.mbtx`.

- `openspec check` keeps the checks, messages and exit codes of the script. `openspec check --bundle`
  also checks that the lock records this tool version and that the files match this binary.
- `openspec install` installs the `html-design` bundle and writes lock format 2. It deletes an unedited
  script copy and its feature, and refuses an edited one before it writes anything.
- `openspec setup` regenerates the core agent skills with isolated OpenSpec preferences.
- `--json` for `check` and `version`.
- Five native archives with `checksums.txt` and GitHub build provenance attestations. Windows on Arm uses
  the x64 archive. The mise entry, the attestation check and the migration steps are in
  `apps/tools/README.md`.
