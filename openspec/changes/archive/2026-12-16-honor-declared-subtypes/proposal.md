# Proposal

## Why

A team can define `Enterprise Suite` in RDF as a subclass of `Product Suite`, and the data dictionary shows it. But a document of the type `Enterprise Suite` is not in the product catalog, no product rule checks it, and the CLI does not list it. The code compares the type of a document with a fixed list of names. The workflow ledger does the same with the kind of an effort.

The owner decided that [the vocabulary is open](../../../kb/mission-control/decisions/0026-the-vocabulary-is-open.md). This change makes the decision true for products and efforts. Workstream, Milestone and Roadmap come after it and need the same mechanism.

## What Changes

- Mission Control finds the nearest built-in ancestor of a type through `rdfs:subClassOf` and uses the behavior of that ancestor. The exact type stays visible.
- A subtype of Product, Product Suite, Component, Charter, Requirements or Capability gets the catalog, the links, the rules and the edits of its ancestor. An edit does not change the type in the file.
- `mission-control kb validate` and the server give the same answer for the same files.
- The built-in vocabulary gets the class `Effort` and a class for each kind that exists today. A team can register an effort with a kind that it declared.
- The ledger keeps a kind that it does not know. It does not refuse the record.
- Mission Control reports a type that is circular or that has two unrelated built-in ancestors. It does not guess.
- The built-in classes keep their parents. A file of a mount cannot change them, and it cannot change a class that the workspace declares.
- A link to a registered effort must name the kind of that effort. Today the ledger accepts a wrong kind, and the progress of the effort does not count the link.

### Concepts

This change adds no domain concept. It uses Product, Product Suite, Component, Charter, Requirements, Capability and Effort, which exist. A workspace extends each of them with one `rdfs:subClassOf` statement in an RDF file, with no change to the code.

### Out of scope

- Workstream, Milestone and Roadmap as built-in concepts, and GitHub Milestones as a source.
- The removal of the effort kind `FeaturePush`. The change that adds Workstream and Milestone does it. Old records stay readable.
- SHACL validation. Shapes are shown and not evaluated, as today.
- A picker for declared types in Products Studio. A person creates the first document with a text editor, and can then edit it in Studio.
- Subtypes of workflow roles, artifact kinds and work items.

## Capabilities

### New Capabilities

- `resource/declared-types`: How Mission Control finds the built-in behavior of a type that a workspace declares in RDF.

### Modified Capabilities

- `okf/product`: The product profile applies its rules to declared subtypes.
- `app/products`: The catalog shows and edits resources of a declared subtype with their exact type.
- `app/data-dictionary`: The built-in vocabulary defines Effort and its kinds.
- `app/workflow-ledger`: An effort can have a declared kind, and an unknown kind stays readable.
- `cli/product`: The list shows the exact type.
- `cli/kb-validate`: The command reads the declared types of the workspace.

## Tracking

The decision is [0026](../../../kb/mission-control/decisions/0026-the-vocabulary-is-open.md). Create the tracker items after the owner approves this proposal, and add their IDs to `tasks.md`.

## Impact

The published modules change in these places:

| Module | Change |
| --- | --- |
| `moonrockz/mission-control-knowledge` | The type index, and an optional argument for the product profile and its helpers |
| `moonrockz/mission-control-contracts` | An optional declared type on products, components and efforts, and a declared effort kind |
| `moonrockz/mission-control-server` | The server builds the index from the dictionary files and gives it to the catalog, the rules and the ledger |
| `moonrockz/mission-control-cli` | `kb validate`, `product list` and the effort options |
| `moonrockz/mission-control-web` | The label of the exact type |

Compatibility has three parts:

| Part | Effect |
| --- | --- |
| JSON replies | Additive. A reply without declared types has the same bytes as before |
| Stored ledger and shared journal | v0.18.0 and earlier cannot read a ledger or a journal that has a declared kind. Records without one do not change |
| MoonBit source | Some callers must change. The table below gives each step |

The generated interfaces at `main` and at this change differ for callers in these places. A direct call of a function or of the constructor `ProductProfile()` needs no change, because each new argument is optional. A caller that passes one of the changed functions as a value needs a closure.

| Public type | Change | Step for a caller |
| --- | --- | --- |
| `DeclaredProduct`, `DeclaredComponent`, `DeclaredCapability`, `ProductRequirementDoc`, `ArchivedProductResource` and `ArchivedCapability` in `mission-control-contracts/app` | New field `declared_type` | Add `declared_type: None` to each literal |
| `WireDictionaryConcept` in `mission-control-contracts/app` | New field `builtin_ancestor` | Add `builtin_ancestor: None` to each literal |
| `WireEffortKind` in `mission-control-contracts/app`, `EffortKind` in `mission-control-server/workflow_ledger` | New cases `Declared` and `Unknown` | Add the two cases to each exhaustive `match`. `label()` gives the text to show |
| `WorkflowLedgerWireError` in `mission-control-contracts/app` | New case `InvalidEffortKind` | Add the case to each exhaustive `match` |
| `ProductProfile` in `mission-control-knowledge/product` | Its fields are private | Replace `ProductProfile::{ }` with `ProductProfile()` |
| `LoadedWorkspaceProducts` and `LoadedDictionary` in `mission-control-server/core` | New field `types` | Add `types: TypeIndex::empty()` to each literal |
| `WorkerOp` in `mission-control-server/core` | New case `ResolveEffortKinds` | Add the case to each exhaustive `match` |
| `LedgerLinkRejection` in `mission-control-server/workflow_ledger` | New cases `EffortKindMismatch` and `UnknownEffortKind` | Add the two cases to each exhaustive `match` |
| `ProductComponentSummary` and `ProductCapabilityRecord` in `mission-control-cli/output` | New field `declared_type` | Add `declared_type: None` to each literal |

A 0.x version with breaking changes is a minor release. `git cliff --bumped-version` gives 0.19.0 for the next release.

See the migration plan in [design.md](design.md#migration-plan).
