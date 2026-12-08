# Compiler contracts and formal proofs

Use this reference for the assessment required by `CODING_STANDARDS.md`, or
when a change touches declarations, proof contracts, or their dependencies.
Record the property, the chosen check, and why it adds value. A sentence is
enough. Do not add declarations or proofs that only repeat an existing check.

## Select the check

- Use `declare` when a separately agreed interface should constrain an
  implementation, such as an API designed before its implementation. Keep
  behavioral expectations in independent tests or proof contracts. The
  compiler checks the signature, not the intended result.
- Consider a formal proof for a precise pure invariant, such as an algorithm's
  bounds relationships or a state transition that must preserve an invariant.
  Use it when checking all modeled inputs adds value beyond sampled tests.
  Name the obligation and its required input domain before writing the proof.
- If the tool cannot express or discharge that obligation, record the limit
  and the alternative evidence. Leave any unmet closure condition unresolved.
  Documentation, I/O effects, and platform behavior still need their own
  relevant checks.

## Check declared interfaces

Run the compiler on the affected packages and their supported targets:

```shell
mise exec -- moon check <package> --target <target> --deny-warn --warn-list '+68'
```

Warning 68 is `declaration_unimplemented`. Explicitly enabling it prevents a
manifest suppression from hiding a missing implementation. Require a matching
implementation before completion. A signature check does not establish
behavior. See [MoonBit declarations](https://docs.moonbitlang.com/en/stable/language/fundamentals.html#functions).

## Prove the stated obligation

MoonBit enables proofs per package with `proof_enabled = true` in `moon.pkg`.
Program contracts use `proof_require` and `proof_ensure` in `.mbt`; logical
predicates and lemmas can live in `.mbtp`. Run:

```shell
mise exec -- moon prove <package>
```

Inspect the goal report, not only the process status. Require each obligation
used as closure evidence to be discharged. Zero proved goals, unknown results,
timeouts, and skipped obligations cannot establish that property. Check that
the preconditions admit the required valid inputs; an impossible precondition
can make a false postcondition pass. Use valid witnesses and negative controls
where practical to check that the contract detects the intended defect.

Record the checked revision, command, required goals and results, input domain,
assumptions, and model limits. Record the MoonBit, Why3, and solver versions
and configuration. Include proof preludes or overrides when used.

The current verifier uses unbounded integers. A package-targeted proof assumes
its dependencies, and `proof_axiomatized` items are trusted rather than proved.
Record these assumptions; do not add an assumption merely to close a failed
goal. Run proofs for affected repository dependency contracts, and identify
external contracts that remain trusted. Keep runtime boundary, overflow,
integration, and target-specific tests. See [MoonBit verification](https://docs.moonbitlang.com/en/stable/language/verification.html).

## Integrate production proofs

A change that introduces production proof obligations must pin the required
proof toolchain through mise and run those obligations through repository tasks
and CI. Check tool availability on the supported platforms before relying on
it. Include any new CI job in `ci-ok`. A local probe with a system-installed
solver establishes local capability only.

Proof checks are additional checks for the affected proof packages and
contracts. They do not replace the Strict gate or its conditional tests. Rerun
affected proofs when source, dependencies, specifications, assumptions,
toolchain, prover configuration, or the proof model changes.
