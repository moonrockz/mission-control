# Trial the DRY assessment

From the root of Mission Control, run `mise run checks -- draft dry`. The draft
uses the CLI from source on six labeled snapshots. It checks the report for
each example. Default validation omits this draft.

| Case in each language | Expected report |
| --- | --- |
| `copy` | One new implementation, 80 match points, 92 reuse points and 90 change points |
| `clean` | Different operations, no match and 100 change points |
| `incomplete` | The same match as `copy` with required caller data missing and no change score |

A mismatch fails the fixture test. Findings in your own code have no effect
on the exit status. Use `mission-control dry < snapshot.json` in a consumer.
See [Assess source reuse](../../../docs/guides/source-reuse.md) for the
snapshot format, permits and known limits.

These examples declare package direction and targets for the trial. They
do not run a build or supply a complete caller index. The checks of the
WebAssembly and native adapters run separately in the extension and launch
suites. Promotion requires a separate decision under the
[factory check lifecycle](../../../SOFTWARE_FACTORY.md#factory-check-lifecycle).
