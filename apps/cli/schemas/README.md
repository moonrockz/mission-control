# JSONL record schemas

One JSON Schema (draft-07) for each compatibility line of each record type of
the `mission-control` JSONL output. A line is an object with the record version
`v` and one key that names the record type:

```json
{"v":"0.1.0","finding":{"severity":"error","rule":"decision-needs-owner","subject":"document","bundle":"design","path":"/decisions/0001.md","message":"The decision has no owner."}}
```

Each type has the file of its compatibility line. `<type>/<line>.json`
describes the object under that key for every version of that line. For
example, `finding/0.1.json` describes every version `0.1.x`. The types
`project`, `workspace`, `delivery.run`, `delivery.parked_run`, `product`,
`product.capability` and `product.policy_baseline`
write version `0.2.x`, and `workspace.source` and
`workspace.source.problem` write version `0.3.x`. Earlier compatibility-line
files (`0.1.json`, `0.2.json`) stay unchanged for readers of older lines. The
other types write version `0.1.x`. Before 1.0.0, a change of the minor part
breaks compatibility and a change of the patch part only adds optional fields.
Each field has `x-since`, the record version that added it. The top-level keys
`v`, `seq`, `ts`, `run` and `src` are reserved.

Some optional fields came in a later release with no change of `v`. In `product`
0.2.0 these are `shared_components`, `policy_summary`, `declared_type` and the
fields `attributes` and `source_paths` of a component. In `product.capability`
0.2.0 it is `declared_type`. Thus a reader must accept a record without them.

In `workflow.ledger_links` 0.1.0, the kind of an effort is a string for a
built-in kind and an object `{"Declared": {...}}` for a kind that the project
declares. A script that reads the kind must accept both.

The `dry.report` record contains a versioned source assessment. See
[Assess source reuse](../../../docs/guides/source-reuse.md) for its fields.

`tests/cli-laws` checks each generated record against its schema.
