---
title: Validate knowledge bundles
summary: Check OKF bundles, sets of related documents or one document with mission-control kb validate, add your own rules as YAML rule packs, and send JSONL findings to other tools.
order: 5
---
# Validate knowledge bundles

`mission-control kb validate` checks OKF bundles. It runs the OKF conformance
rules, the advisory rules, the built-in profiles that you turn on, and your own
rule packs. It writes findings as text or as JSONL.

## Check a bundle, a set or one document

| Command | What it reports |
| --- | --- |
| `mission-control kb validate` | every bundle at or below the working directory |
| `mission-control kb validate docs/design` | every document at or below `docs/design` |
| `mission-control kb validate docs/design/decisions/0001.md` | one document |
| `mission-control kb validate docs --select type=Decision --select tag=api` | the documents that match every filter |
| `mission-control kb validate 0001.md --related` | the document and the documents linked to it or from it |
| `mission-control kb validate 0001.md --related=2 --direction in` | the documents that link to it, two steps away |

Every rule reads the whole bundle and its link graph. The targets only choose
which findings the command reports. So a check of one file still reports a
broken link in another file that points to it, when you add `--related`.

`--related` does not follow the links of `index.md` and `log.md`, because they
link to most of a bundle. It adds them to the set.

The command exits with 0 when the check passes, 1 when it fails (any error, or
any warning with `--strict`) or cannot run, and 2 for a usage error.

## Add your own rules

A rule pack is a YAML file. This pack makes each decision record name an owner,
and checks that each accepted decision links to an intent:

```yaml
pack: team-decisions
vocabulary:
  - key: owner
rules:
  - name: decision-needs-owner
    severity: error
    select: { type: Decision }
    require: { fields: [owner] }
  - name: accepted-decision-cites-intent
    select: { type: Decision, status: accepted }
    links: { to: { type: Intent }, min: 1 }
tests:
  - fixture: fixtures/missing-owner
    expect:
      - { rule: decision-needs-owner, path: /decisions/0001.md }
```

Turn it on for one run with `--use rules/decisions.yaml`, for a repository in
`.config/mission-control/config.toml` (or `.yaml`), or for one bundle in the frontmatter of
its root `index.md`:

```toml
# .config/mission-control/config.toml
[kb]
use = ["openspec", "./rules/decisions.yaml"]
overridable = ["accepted-decision-cites-intent"]

[kb.weight]
decision-needs-owner = "8"
```

```yaml
# docs/design/index.md frontmatter
x-mission-control:
  use: [.rules/design.yaml]
  disable: [accepted-decision-cites-intent]
  weight:
    decision-needs-owner: "12"
```

Write each weight as text (for example `"0.125"`) so every decimal digit stays exact; a TOML number is read through IEEE-754 floating point before conversion to the shortest plain decimal text.

A bundle and the command line can add rules, raise a severity, raise the weight of a rule that already has a positive weight at the configuration, and replace a rule defined in the same layer (`replaces:`). They can lower a severity, lower a weight, turn off a rule, or replace an inherited rule only when the configuration marks it as overridable. They can never give a weight to a rule whose configuration weight is zero, and never replace a policy rule of the merge itself. Each refused change is a `rule-override-refused` finding, so a copied bundle cannot hide or weaken a house rule.

The [rule pack format](../../pkgs/okf/packs/README.mbt.md) lists every check:
`require`, `field` with `one-of`, `links`, `unique`, `section`, `parts`, and `rego`. The
[configuration guide](../../apps/cli/settings/README.mbt.md) lists every file
that the command reads.

## Classify document parts and control fact trust

A rule pack can add a `classify:` section that matches outline parts (sections,
lists, code blocks, paragraphs, tables) and attaches facts to them. Rules can
select parts with `select: { part: { ... } }` and count matching parts inside a
document or part with `parts: { of: { ... }, min, max }`.

```yaml
pack: team-runbooks
classify:
  - name: runbook-step
    in: { type: Runbook }
    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    assert: { type: Step, number: "{number}", name: "{name}" }
  - name: runbook-command
    match: { kind: code-block, inside: { type: Step } }
    assert: { type: Command }
rules:
  - name: runbook-needs-step
    select: { type: Runbook }
    parts: { of: { type: Step }, min: 1 }
```

Every fact keeps the origin that stated it: the resource itself (frontmatter),
built-in code and profiles, the configuration (`PolicyRoot`), one bundle layer
(`BundleLayer`), or the command line (`CommandLine`). A rule counts only facts
from the resource, built-in code, its own layer, and higher layers. A bundle
layer (`team-x`) therefore cannot bypass a configuration rule such as
`requirement-needs-scenario` by classifying ordinary lists as `Scenario`: the
configuration rule still reports the requirement and notes how many untrusted
parts came from `the bundle team-x`.

To let a rule count facts from lower layers, either set `trust-lower-facts: true`
on the rule in its pack or list the rule name under `kb.trust_lower_facts` in
the configuration file:

```toml
# .config/mission-control/config.toml
[kb]
use = ["./rules/specs.yaml"]
trust_lower_facts = ["requirement-needs-scenario"]
```

Only the configuration accepts `trust_lower_facts`; setting it in a bundle's
`x-mission-control` frontmatter is reported as an unknown setting.

## Use the output in a pipeline

With `--format jsonl`, each line of standard output is one record: the version
`v` of the record type, and one key that names the type.

```json
{"v":"0.1.0","finding":{"severity":"warn","rule":"link-broken","subject":"document","bundle":"design","path":"/decisions/0001.md","line":6,"message":"the link to `/intents/0009.md` does not resolve"}}
{"v":"0.1.0","summary":{"errors":0,"warnings":1,"info":0,"fails":false,"checked":3}}
```

Select records with `jq`, and send them back to the command to check the same
documents and their neighbours again:

```shell
mission-control kb validate docs --format jsonl \
  | jq -c 'select(.finding.rule == "link-broken")' \
  | mission-control kb validate --stdin --related --format jsonl
```

A record type keeps its key when it changes. Before version 1.0.0, a change of
the minor part breaks compatibility and a change of the patch part only adds
fields. The [record schemas](../../apps/cli/schemas/README.md) describe each
type.
