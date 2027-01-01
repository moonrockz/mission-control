# OpenSpec extensions

`moonrockz/openspec-ext` is the library behind `mission-control-tools openspec`. It owns the shared
`html-design` bundle: proposal, capability specs, an offline `design.html`, and tasks. Repository context,
tracking and approval rules stay in each consumer's `AGENTS.md` and `openspec/config.yaml`.

For Markdown designs, the tools release publishes the separate `moonrockz-design.zip` archive.
See the [tools guide](../tools/README.md#use-the-markdown-schema).

Consumers do not use this module directly. They pin the released `mission-control-tools` binary; see
[apps/tools/README.md](../tools/README.md) for the install entry, the commands and the migration from the
old `scripts/openspec-ext.mbtx` copy.

## Packages

| Package | Content | Targets |
|---------|---------|---------|
| `moonrockz/openspec-ext` | The bundle files, the config migration, the typed lock (format 1 and 2), the retired files and the pure snapshot and bundle checks. No I/O. | wasm, wasm-gc, js, native |
| `moonrockz/openspec-ext/host` | `install`, `check` and `setup`: file reads and writes, symlink guards, the retirement of old files and the isolated `openspec init`. | wasm, native |

The host uses `moonbitlang/async` file and process support, which has no JS or wasm-gc backend. The wasm
build runs under `moonrun` (`moon run`), which supplies the file system host.

## Narrative designs

The bundle guides authors through a concrete user or system journey. A running example connects the
stages. Each decision explains the constraint, choice, reason and alternatives. The prose explains
the behavior even when diagrams are hidden. Use state diagrams for state machines, sequence diagrams
for ordered interactions, flow diagrams for data flow, and BPMN for business processes. Give each
inline SVG figure a caption and link to it from the relevant prose. Include significant failures and
recovery in the journey.

Scale the narrative to the change. A short paragraph and one example can be enough. Do not force personas,
diagram quotas or repeated motivation. Separate observed behavior, proposed interfaces and assumptions.
Requirements and scenarios remain normative and testable; explanatory context for a new capability goes
under Purpose so it survives archive. Required artifact sections and decision identifiers stay intact.

### Follow a retry through a change

[Moonbase’s issue delivery journey](https://github.com/moonrockz/moonbase/blob/main/kb/standards/user-journeys.md)
shows where this retry fits between issue intake and verification.

Suppose a maintainer tracks an issue and the reply gets lost. How can they
retry without creating duplicate work? Try the same example in either schema.

1. In the proposal, describe the goal. The maintainer wants one place to follow a fix.
2. In the design, follow the **Track the issue** journey step. The save succeeds,
   the reply is lost and a retry finds the original item. This can happen in one
   workflow stage. A Mermaid journey can show actors and their experience if
   scores are available. Prose alone works too.
3. In the spec, state the rule and keep a normal OpenSpec scenario. For example,
   use this EARS rule as R1. If you already have a Gherkin feature, reference
   its tagged scenario instead of copying it into the change.

> When a maintainer tracks an issue already tracked in the same workspace, the system SHALL return the existing work item and leave the number of work items tracking that issue unchanged.

```gherkin
Feature: Track a GitHub issue

  @issue-delivery.track @R1
  Scenario: Retry after the first reply is lost
    Given I tracked issue 42 from "example/calendar" in this workspace
    And the reply was lost after the work item was saved
    When I track the same issue again
    Then I receive the original work item
    And exactly one work item tracks that issue in this workspace
```

4. In the tasks, record how to check R1. Bind the scenario steps to executable
   code or link R1 directly to a property test. For the property, repeat the
   request and check both the returned identity and the matching item count.
   Try inserting a duplicate while still returning the original ID. Both
   verification paths should catch the change in count.

The example above is unverified until a check runs. Link its result and the
tested revision in your review. A passing run on an earlier revision remains
historical evidence. When a change has no user journey, omit it. A pure
refactor can still use `skip_specs: true` without adding a requirement.

## Files and updates

`bundle.mbt` is the source for all shared files. Each raw multiline literal is one installed file. Change it
here, test it, and run `mise run openspec:install`, which updates the installed copy in
`tests/openspec-ext-fixtures/`. In a repository, the managed set is
`openspec/schemas/html-design/` only: `schema.yaml`, four templates, `LICENSE` and `NOTICE`. Consumers commit
these files, because OpenSpec reads them.

The ownership lock (`openspec/extensions.lock.json`, format 2) records the tool module, the tool version and
the SHA-256 of each managed file. A check never writes. The snapshot check compares the files with the lock;
the bundle check also compares the lock tool version and the files with the bundle of the tool.

An install replaces only missing files, identical files, or files that still match the previous lock. It
refuses unmanaged conflicts and local edits before writing anything. A file that an older bundle managed and
this bundle does not (`scripts/openspec-ext.mbtx` and its feature) is deleted when it still has the digest of
the previous lock, and stops the install when it does not. Only these fixed paths are ever deleted. To adopt
an existing custom schema, review it, move its policy into the project config, and move the old schema aside
before installing. Unsupported YAML layouts fail before writes; ordinary block configs retain comments and
all values except the default schema.

The lock is written last. An interrupted install can leave partial files; rerun the same version to repair
them. Concurrent installation in one repository is unsupported. Symlink destinations are refused.

Existing changes keep their `.openspec.yaml` schema and their original designs. A default-schema change
applies to new work.

## Verify

```shell
mise exec -- moon test apps/openspec-ext/* apps/tools/* apps/tools/*/git tests/openspec-ext-acceptance --target native --deny-warn
mise run openspec:check
(cd tests/openspec-ext-fixtures && mise exec -- openspec schema validate html-design)
mise exec -- openspec validate --all --strict
```

The packaged host uses the module dependencies in `moon.mod`, including `moonbitlang/async@0.22.10`,
which cross-compiles on Linux with `moonrockz/zig-cross@0.4.1`.
