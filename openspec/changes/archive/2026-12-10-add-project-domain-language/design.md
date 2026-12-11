# Design

## Context

See [proposal.md](proposal.md) for the reason. This section gives only the facts of the code that shape the design. Each fact was read in the code at commit `694f8dff`.

- **The Data Dictionary already loads a folder tree.** The server reads each RDF file at each depth of `.mission-control/dictionary/` into the one local graph `urn:mc:dict:local` (`openspec/specs/app/data-dictionary/spec.md`). The loader is the pure function `inspect_workspace_dictionary` (`pkgs/server/core/dictionary.mbt:726`), which returns an `Inquiry` that a caller answers with file operations.
- **The audit is a substring search.** `audit_intent_prose` (`pkgs/server/core/dictionary.mbt:249`) skips the intrinsic vocabulary (line 259), makes the line and the label lower case, and tests `lower_line.contains(...)` (lines 283 and 308). It reports a non-preferred label only when the line does not also have the preferred label (line 309). It takes the replacement of a deprecated concept from the first `skos:related` link (line 288). It gives one finding for each document and label, and no line number.
- **The one write of the server replaces statements.** `merge_local_concept_turtle` (`pkgs/server/core/dictionary.mbt:35`) removes each statement of the subject when the label exists, and writes the file again with a fixed list of prefixes (line 110). It writes only `local.ttl`.
- **The Turtle writer sorts, but its text is not yet a canonical form.** `serialize_turtle` (`pkgs/rdf/turtle.mbt:113`) sorts the triples (lines 120 to 121), writes a declaration only for a prefix that a triple uses, and writes no comment. It writes the declarations in the order of first use, not in the order of its list of prefixes, and it writes a triple two times when the caller gives it two times. The order of two IRIs is by length first (`pkgs/rdf/vocabulary.mbt:168`). `parse_turtle` does not return the prefix declarations of a document and takes no base IRI; `parse_rdf` takes one.
- **A blank node label can start with `-`.** `BlankNodeId` accepts `[A-Za-z0-9_.-]+` (`pkgs/rdf/terms.mbt:335`). Turtle does not accept a label that starts with `-`, so the writer can give a text that the reader refuses.
- **The loader gives each dictionary file a base IRI.** `parse_dictionary_file` parses a file with the base IRI `https://mission-control.local/files/workspace/<path>` (`pkgs/server/core/dictionary_walk.mbt:433`), so a file can have the subject `<#stage>`.
- **The server has two ways to write a file.** `write_private` gives the permissions `0o600`, for a file with a secret. `write_config_file` gives `0o644`, for a file that a team shares (`pkgs/server/files.mbt`). Both replace the file in one step.
- **`kb validate` does not run on Windows.** The `kb` commands stop with a message on Windows (`apps/cli/command/execute.mbt:21`), because they read files through the OKF store, which has POSIX paths only. The task said that the new group runs "like `kb validate`". The new group must not copy this limit.
- **The CLI already uses the pure server core.** `apps/cli/command` imports `moonrockz/mission-control-server/core` (`apps/cli/command/moon.pkg:20`). No new shared package is necessary.
- **The command tree is a closed list.** `pkgs/contracts/contract.mbt` has the `Command` and `Noun` enums, and the requirement `Command tree` of `contracts/commands` names each noun. A noun without a verb gives `MissingVerb` (`pkgs/contracts/contract.mbt:156`). The code also has the noun `agent` and the command `token` (`pkgs/contracts/contract.mbt:6`), which the text of the requirement `Command tree` does not name. This change copies that requirement, so it adds the two names.
- **A check script cannot import this repository.** A `.mbtx` file cannot import a package of this repository (`CODING_STANDARDS.md`, section 4). A draft check that needs a tool runs it as a process, as `checks/drafts/delivery-convergence/check.mbtx:454` runs Git.
- **`Spec Delta` was a name in the code.** When this design was written, it was the type name of the OKF OpenSpec profile and a role of the intent model. The change `use-neutral-requirements-language` of this campaign replaced it in those layers with the type `Requirements Specification`, the fact `baseline` (`proposed` or `current`) and the fact `requirement-change` (`added`, `modified` or `removed`). The words stay where they name the file of OpenSpec: in the OpenSpec profile, in the template heading `# Spec Delta` and in the review skills. The documentation of OpenSpec says "delta spec".[^openspec]

## Goals / Non-Goals

**Goals:**

- One place for each domain term, which a person, an agent, the server and a check read in the same way.
- A command that records a term in one step during a conversation, on each system, and that never damages a dictionary file.
- The same audit result from the command and from the server.
- A vocabulary for the delivery model that the other changes of the campaign `delivery-visibility` can use at once.

**Non-Goals:**

- A better matching rule for the audit. This design keeps the substring rule and measures its cost (see [AUD-1](#aud-1-one-audit-function-with-line-numbers)).
- Types or views for the delivery model.
- A general RDF editor. The command adds a concept, a label and a deprecation mark. A person writes the classes, the properties and the mappings in the Turtle file.
- A lock between the command and a server that runs at the same time.

## Decisions

The decisions follow one example. During a design conversation, the owner and an agent find that the guidance uses three words for one thing: "stage", "workflow state" and "workflow node". They agree that `Stage` is the term. The sections show where the term lives ([DICT-1](#dict-1-the-dictionary-folder-replaces-contextmd) to [DICT-6](#dict-6-rules-for-the-labels)), how the agent records it ([CLI-1](#cli-1-a-top-level-noun-with-its-own-file-port) to [CLI-6](#cli-6-exit-codes-and-records)), how the audit finds the old words ([AUD-1](#aud-1-one-audit-function-with-line-numbers) to [AUD-3](#aud-3-paths-and-containment-of-an-audit)), and how the skill and the check keep the vocabulary in use ([SKILL-1](#skill-1-a-skill-without-an-agent), [CHECK-1](#check-1-draft-check-that-runs-the-command)).

### DICT-1. The dictionary folder replaces `CONTEXT.md`

The project data dictionary is these files:

```text
.mission-control/dictionary/
  delivery-model.ttl      RDFS classes and properties of the delivery model
  artifact-kinds.ttl      SKOS scheme of the artifact kinds
  software-factory.ttl    SKOS scheme of the terms of the software factory
  frameworks/
    openspec.ttl          one SKOS scheme for each framework,
    bmad.ttl              with mappings to the artifact kinds
    lid.ttl
    spec-kit.ttl
```

The loader reads each depth, so `frameworks/` needs no setting. All the files load into the one local graph. `CONTEXT.md` has no term, so the delete loses nothing. `tests/okf-fixtures/README.md:12` also has the text `CONTEXT.md`, but it is about the files of a test bundle and does not change.

`.gitattributes` gets the line `.mission-control/dictionary/** text eol=lf`, because a test compares the bytes of these files with the canonical form.

Alternative: keep `CONTEXT.md` as a generated view of the dictionary. Rejected: a generated file is a second place to read, and an agent that edits it by habit loses its work.

### DICT-2. RDFS classes for the model, SKOS schemes for the lists

The delivery model has things that later changes make instances of: a workflow has stages, and a work item is in a stage. These are classes and properties, so `delivery-model.ttl` uses RDFS. The artifact kinds, the terms of the software factory and the terms of the frameworks are lists of names with definitions, so they are SKOS concept schemes. The Data Dictionary shows both, because the vocabulary projection gives a term for a class, a property and a concept (`openspec/specs/rdf/core/spec.md`, requirement `Vocabulary term projection`).

| Item | Rule | Example |
| --- | --- | --- |
| Class | UpperCamelCase local name, `rdfs:label`, `rdfs:comment` | `delivery:WorkItem` |
| Property | lowerCamelCase local name, `rdfs:label`, `rdfs:comment`, `rdfs:domain`, `rdfs:range` | `delivery:producedBy` |
| Concept | slug local name, `skos:prefLabel`, `skos:definition`, `skos:inScheme` | `kind:requirements-specification` |
| Non-preferred label | `skos:altLabel`, on a class or a concept | `"workflow state"@en` |
| Language | each label and each definition has the tag `en` | `"Stage"@en` |

The diagram [Classes and links of the delivery model](#classes-and-links-of-the-delivery-model) shows the ten classes and the thirteen properties, and the table below it gives the definitions.

A class has one label statement, `rdfs:label`. The owner asked for `rdfs:label`, `rdfs:comment` and SKOS labels. This design uses the SKOS label `skos:altLabel` on a class and does not add a `skos:prefLabel` that repeats the `rdfs:label`, because two statements for one label can become different.

#### Classes and links of the delivery model

```mermaid
classDiagram
  class Workflow
  class Stage
  class Transition
  class Gate
  class Contract
  class Artifact
  class ArtifactKind
  class Producer
  class WorkItem
  class Layer
  Workflow --> Stage : hasStage
  Workflow --> Transition : hasTransition
  Workflow --> Layer : definedIn
  Transition --> Stage : fromStage
  Transition --> Stage : toStage
  Transition --> Gate : hasGate
  Stage --> Contract : hasContract
  Contract --> ArtifactKind : requires
  Contract --> ArtifactKind : produces
  Artifact --> ArtifactKind : ofKind
  Artifact --> Producer : producedBy
  WorkItem --> Stage : inStage
  WorkItem --> Workflow : followsWorkflow
```

| Class | Definition |
| --- | --- |
| Workflow | A named definition of stages, transitions and contracts. A preset supplies a workflow, or a team writes it. |
| Stage | A place where a work item is. A stage maps to a state of an OKF register. |
| Transition | A permitted move of a work item from one stage to a different stage. |
| Gate | A check on a transition: a Rego policy, a score floor or an approval. |
| Contract | The artifact kinds that a stage requires before a work item enters it, and the artifact kinds that the stage produces before the work item leaves it. |
| Artifact | A thing with an identity, a producer and a status that a check can read. Examples: a file, a pull request, a check result, a review verdict, an approval. |
| Artifact kind | A category of artifacts, such as a design or a pull request. The scheme of the artifact kinds lists the categories. |
| Producer | The actor who owes an artifact: a person, a team, an agent or CI. |
| Work item | One thing that moves through a workflow, such as a change or a wave of a campaign. A work item does not need a change folder. A run is the record of the work on a work item, and is not a work item. |
| Layer | A source of workflow definitions: a preset, a workspace or the policy root. A layer can only make the layer below it stricter, unless the policy allows more. |

"Stage maps to a state of an OKF register" agrees with the code: a `Register` has `StateName` states and transitions with obligations (`pkgs/okf/register.mbt`).

The owner named the properties `requires`, `produces`, `producedBy`, `inStage` and `hasGate`. The other eight properties of the diagram are the minimum that connects each class to the model.

Each concept of `artifact-kinds.ttl` has two `rdf:type` statements: `skos:Concept` and `delivery:ArtifactKind`. The type is explicit because the loader makes no inference. A statement `delivery:ArtifactKind rdfs:subClassOf skos:Concept` gives the wrong direction (each artifact kind is then a concept, but no concept becomes an artifact kind), and no code reads it. With the explicit type, a reader finds in the file that a concept is in the range of `requires`, `produces` and `ofKind`. The cost: `dictionary add --file artifact-kinds.ttl` makes a `skos:Concept` only, so a person adds the second type in the file and runs `format`. The test of the dictionary ([DICT-6](#dict-6-rules-for-the-labels)) fails until the type is there.

The owner decided that a run is the record of the work on a work item, and is not a work item. The definition of `Work item` says so. The class `WorkItem` and its links do not change.

Alternative: SKOS concepts for the model also. Rejected: the later changes need a domain and a range for each link, and SKOS has no such statements.

### DICT-3. Artifact kinds, and why `Spec Delta` is a mapping

`artifact-kinds.ttl` has the scheme `kind:scheme` and these concepts. The owner named eleven kinds: Requirements specification, Proposal, Design, Task list, Pull request, Check result, Review verdict, Owner approval, Security sign-off, Test and Code. Five kinds are additions. `Approval` is the general kind of the two approvals, and the delivery flows of `SOFTWARE_FACTORY.md` produce a `Wave plan`, `Documentation`, an `Issue` and a `Release`.

| Kind | Definition |
| --- | --- |
| Requirements specification | A document that states what a system shall do, in requirements that a test can check. |
| Proposal | A document that states why a change is necessary and what it changes. |
| Design | A document that states how a change does its work, with the decisions and their reasons. |
| Task list | The steps of the work of a change, each with a mark for done or not done. |
| Wave plan | The list of the changes of a campaign, in the order and the groups in which they land. |
| Code | The source files of the product and of its tools. |
| Test | An automatic procedure that shows that code obeys a requirement. |
| Documentation | Text that tells a user or a contributor how to use or change the product. |
| Pull request | A request to merge the commits of a branch into a target branch. |
| Check result | The result of one automatic check on one commit. |
| Review verdict | The result of a review of a piece of work by a person or an agent that did not write it. |
| Approval | A recorded decision of a person with authority that a piece of work can continue. |
| Owner approval | An approval by the owner of the repository or of the campaign. Broader: Approval. |
| Security sign-off | An approval that the work obeys the security rules. Broader: Approval. |
| Issue | A tracked record of a piece of work or of a defect. |
| Release | A published version of the product. |

The owner gave ISO/IEC/IEEE 29148 as the source of the term `Requirements specification`. The text of the standard is not free and was not read for this change. The concept records the standard in a `skos:note`, and the definition is in the words of this project.

The owner's decision said that `Requirements specification` replaces "Spec Delta". This design does not record `Spec Delta` as a non-preferred label or as a deprecated term of this repository, for two reasons from the code:

1. The words stay in the places that name the file of OpenSpec: the code of the OpenSpec profile, the template heading of the specs, a guide and two skills (decision TERM-2 of the change `use-neutral-requirements-language`). An audit that reports each of these lines gives findings that nobody can correct.
2. The term of OpenSpec is "delta spec".[^openspec] It names the document of one change. It is not a second name for the general kind.

Thus `frameworks/openspec.ttl` has the concept `Delta spec` with `skos:closeMatch` to `kind:requirements-specification`. Text about the kind of artifact uses "requirements specification", and text about the OpenSpec file can use "delta spec".

The dictionary agrees with the neutral language of the change `use-neutral-requirements-language`, which the integration branch has:

- The kind has the IRI that decision DICT-1 of that change names, `https://mission-control.local/ns/artifact-kind#requirements-specification`, and the label for people `Requirements specification`.
- A `skos:note` of the kind names the baseline (`proposed`, `current`) and the change of a requirement (`added`, `modified`, `removed`). The two facts are not terms of the dictionary. They are fact keys of the product, and the scheme of the artifact kinds has kinds only. A later change can add a scheme for the facts.
- The two specification terms of OpenSpec map to the kind with `skos:closeMatch`, each with a note that names its baseline. The first version of this design gave `Spec` a `skos:exactMatch`. That was correct while the kind had no baseline. Now the kind has the specifications of each baseline, and a `Spec` of OpenSpec is only the one with the baseline `current`, so the two terms are not interchangeable.

### DICT-4. One mapping scheme for each framework

Each framework file has one `skos:ConceptScheme` with `dcterms:source` for the address of the documentation. A concept has the label that the framework uses, a definition, a `skos:note` with the file name when the framework fixes one, and exactly one mapping to an artifact kind:

- `skos:exactMatch`: the two terms name the same kind.
- `skos:closeMatch`: the terms are near, but the framework adds a rule or a limit.
- `skos:broadMatch`: the artifact kind is more general than the term.

The owner decided that a mapping is exact or close only where the public documentation of the framework supports it. Thus each concept with `skos:exactMatch` or `skos:closeMatch` has a `dcterms:source` statement with the address of the page that supports the mapping, and the test of the dictionary fails for such a concept without its page. A term for which no page supports an exact or a close mapping gets `skos:broadMatch`.

A framework term with no kind that fits is not in the scheme. The lists below name these terms, so that a later change can add a kind.

A framework term for a kind of work item is an `rdfs:Class` with `rdfs:subClassOf delivery:WorkItem`, because the SKOS mapping properties connect concepts, and `delivery:WorkItem` is a class.

The documentation of each framework was read two times on 2026-12-10: for the first version of this design, and again before the files were written, because a framework can change its words. The tables give the mappings of the second read, which are the mappings of the files. The column `Page` gives the page of the `dcterms:source` statement of the concept. The second read changed one mapping: `Code review` of BMAD was a close mapping, and it is now `skos:broadMatch`, because the page describes a review that finds and corrects defects and does not describe its result as a verdict. It also changed one file name: the pages of OpenSpec say `<domain>` for the folder of a spec, not `<capability>`.

**OpenSpec**[^openspec] (`https://mission-control.local/ns/framework/openspec#`)

| Term | File | Mapping | Artifact kind | Page |
| --- | --- | --- | --- | --- |
| Proposal | `proposal.md` | exactMatch | Proposal | `docs/concepts.md` |
| Spec | `openspec/specs/<domain>/spec.md` | closeMatch | Requirements specification | `docs/concepts.md` |
| Delta spec | `specs/<domain>/spec.md` of a change | closeMatch | Requirements specification | `docs/concepts.md` |
| Design | `design.md` | exactMatch | Design | `docs/concepts.md` |
| Tasks | `tasks.md` | exactMatch | Task list | `docs/concepts.md` |

Class: `Change`, a subclass of `Work item`. Not mapped: Capability, Requirement, Scenario, Schema, Archive.

**BMAD**[^bmad] (`https://mission-control.local/ns/framework/bmad#`)

| Term | Mapping | Artifact kind | Page |
| --- | --- | --- | --- |
| Product brief | closeMatch | Proposal | `plan/write-a-prd` |
| PRD | closeMatch | Requirements specification | `start/how-bmad-works` |
| Business requirements document | broadMatch | Requirements specification | `plan/write-a-prd` |
| Architecture | closeMatch | Design | `plan/design-ux-and-architecture` |
| UX design | broadMatch | Design | `plan/design-ux-and-architecture` |
| Code review | broadMatch | Review verdict | `build/review-a-change` |

Classes: `Epic` and `Story`, subclasses of `Work item`. Not mapped: Retrospective, Ticket tree, the roles. The documentation that was read describes version 7. Three terms that older versions used (tech spec, sprint status, implementation readiness check) were not found and are not in the scheme.

**LID**[^lid] (`https://mission-control.local/ns/framework/lid#`)

| Term | File | Mapping | Artifact kind | Page |
| --- | --- | --- | --- | --- |
| HLD | `docs/high-level-design.md` | broadMatch | Design | `README.md` |
| LLD | below `docs/intent/` | broadMatch | Design | `README.md` |
| EARS specs | `<node>-specs.md` | closeMatch | Requirements specification | `README.md` |
| Tests | | exactMatch | Test | `README.md` |
| Code | | exactMatch | Code | `README.md` |

Not mapped: Arrow, Arrow segment, Linkage, Cascade, Intent gap. They name the links between artifacts, not kinds of artifacts.

**Spec Kit**[^speckit] (`https://mission-control.local/ns/framework/spec-kit#`)

| Term | File | Mapping | Artifact kind | Page |
| --- | --- | --- | --- | --- |
| Feature specification | `spec.md` | closeMatch | Requirements specification | `spec-driven.md` |
| Implementation plan | `plan.md` | closeMatch | Design | `spec-driven.md` |
| Data model | `data-model.md` | broadMatch | Design | `spec-driven.md` |
| Contracts | `contracts/` | broadMatch | Design | `spec-driven.md` |
| Tasks | `tasks.md` | exactMatch | Task list | `spec-driven.md` |

Class: `Feature`, a subclass of `Work item`. Not mapped: Constitution, Research, Quickstart.

Two schemes can have the same preferred label, for example `Proposal` of the artifact kinds and `Proposal` of OpenSpec. The audit reports only non-preferred labels and deprecated terms, so the mappings give no finding. A command that needs one term refuses a label of two terms and asks for the IRI (requirement `Term of a write` of [cli/dictionary](specs/cli/dictionary/spec.md)).

### DICT-5. Terms of the software factory

`software-factory.ttl` has the scheme `factory:scheme` in the namespace `https://mission-control.local/ns/factory#`.

| Term | Definition |
| --- | --- |
| Delivery flow | A set of rules that take a change from its requirements to the target branch. |
| Standard flow | The delivery flow with one change, one branch and one pull request. |
| Campaign | A group of related changes that a team delivers together. |
| Campaign flow with landing waves | The delivery flow of a campaign with one requirements pull request, one integration pull request for each landing wave, and one release pull request. |
| CI-optimized campaign flow | The delivery flow of a campaign that integrates the changes on an integration branch without pull requests, and delivers them in one final pull request. |
| Squash wave | One squash merge into the integration branch of a CI-optimized campaign. |
| Landing wave | A group of changes that land in one integration pull request of the campaign flow with landing waves. |
| Integration branch | The branch that collects the changes of a campaign before they go to the target branch. |
| Working branch | The branch of one change of a campaign. |
| Orchestrator | The agent or the person that owns the integration branch of a campaign. |
| Worker | The agent or the person that owns one change of a campaign in its own worktree. |
| Final pull request | The one pull request from the integration branch to the target branch in the CI-optimized campaign flow. |
| Delivery checkpoint | A fixed point at which the agent that does the work runs the agent `delivery-manager` and follows its verdict. |

`Delivery flow` and `Campaign` are additions to the list of the owner, because the other definitions need them. The three flows have `skos:broader factory:delivery-flow`.

The list of the owner had the label `Wave` for the squash merge. The dictionary has `Squash wave`, and no term with the label `Wave`. The reason is a decision that the repository already has: `SOFTWARE_FACTORY.md` says that a rule that names "a wave" without the word "squash" applies only to the campaign flow with landing waves, and that a rule of the CI-optimized campaign flow says "squash wave" (decision FLOW-1 of the change `add-ci-optimized-campaign-flow`). The guidance uses "squash wave" in more than 100 lines. A term `Wave` with the meaning of a squash merge gives a reader of the dictionary the opposite of that rule. The trial of the skill `domain-language` found the conflict. The cost: the label is not the label of the owner's list, and the owner can change it back with one edit of `software-factory.ttl` and of the requirement `Terms of the software factory`.

Two facts about other work:

- `SOFTWARE_FACTORY.md` at this commit says "campaign flow" for the flow with landing waves. The change `add-ci-optimized-campaign-flow` gives it the name "campaign flow with landing waves". The dictionary uses the new name.
- That change said that a later change adds its terms to the dictionary. This change adds them now, by a decision of the owner, and the orchestrator removed the lines from that change on the integration branch.

### DICT-6. Rules for the labels

The audit is a substring search ([AUD-1](#aud-1-one-audit-function-with-line-numbers)). A label of one common word, such as "state", is in many correct lines. Three rules keep the findings true, and a test applies them to the real files:

1. A non-preferred label, and each label of a deprecated term, has two or more words.
2. A non-preferred label is not, without regard to letter case, a label of a different term.
3. A non-preferred label does not contain the preferred label of its term. The audit skips a line that has the preferred label, so it can never report such a label.

An abbreviation of one word, such as "PR", cannot be a non-preferred label. `skos:hiddenLabel` holds it, and the audit does not read hidden labels.

For the example: `Stage` gets the non-preferred labels `workflow state` and `workflow node`, and `Work item` gets `workflow item`, which `openspec/specs/app/workspace-shell/spec.md` uses.

The test is in `tests/cli-acceptance/`. It reads the real `.mission-control/dictionary/`, as `tests/okf-openspec-acceptance` reads the real `openspec/`. `mise run test` runs it. It fails for:

- a load problem;
- a file that is not in the canonical form;
- a label that breaks one of the three rules;
- a concept of `artifact-kinds.ttl` without the type `delivery:ArtifactKind` ([DICT-2](#dict-2-rdfs-classes-for-the-model-skos-schemes-for-the-lists));
- a framework concept with `skos:exactMatch` or `skos:closeMatch` and no `dcterms:source` ([DICT-4](#dict-4-one-mapping-scheme-for-each-framework)).

Alternative: a list of forbidden words. Rejected: the list is never complete, and the rule of two words needs no list.

### CLI-1. A top-level noun with its own file port

The group is `mission-control dictionary`, a new noun. It is not below `kb`, because a `kb` command stops on Windows and reads through the OKF store. The dictionary commands read `FolderPath` values, which carry their platform (`CODING_STANDARDS.md`, section 6).

The parts follow the functional core and imperative shell of the repository:

- **Pure core, `pkgs/server/core`:** the loader (it exists), the audit function ([AUD-1](#aud-1-one-audit-function-with-line-numbers)), the edits of a Turtle file ([CLI-4](#cli-4-a-write-adds-statements-and-keeps-one-canonical-form)), the rules for the labels and the walk of the Markdown files ([AUD-3](#aud-3-paths-and-containment-of-an-audit)). Each function that needs a file returns an `Inquiry`.
- **Command, `apps/cli/command`:** one function for each command. It builds the inquiry, asks the host to answer it, and writes text or records.
- **Shell, `apps/cli/shell`:** one new port of `Host` with the read operations of `@server.Machine` (`look`, `names`, `read_file` with a limit, `real_path`, in `pkgs/server/machine.mbt:3`), one operation that makes a folder, and one write operation that replaces a file in one step with the permissions of a shared file. The tests use a port in memory.

The CLI already answers an `Inquiry` for the mounts, but with a reduced port that cannot look at a folder or resolve a real path (`apps/cli/settings/mounts.mbt`). The dictionary needs the full answers, because the containment rules need real paths.

Alternative: call `derive_dictionary` of the server (`pkgs/server/analysis_executor.mbt:290`) from the shell and give the result to the command. Rejected: the result is the wire type, which has no file of a term and no replacement, and the command package then cannot test the load without the server package.

### CLI-2. Workspace root

The workspace root is the folder of `--root FOLDER`, or the working directory. The command does not search the folders above. When the root has no `.mission-control/dictionary`, the command stops with exit code 2 and names `--root`. The first `add` of a workspace thus needs `--root`, which makes the folder: a mistake in the working directory then makes no folder.

Each relative path of a command is from the workspace root: a `PATH` of an audit, and each path in the output. Thus `audit docs --root /code/app` reads `/code/app/docs` from each working directory, and a script or a check gets the same result from each folder.

Alternative: search the folders above the working directory for `.mission-control/dictionary`, as the first version of this design did. Rejected after the review: a relative `PATH` then has two possible meanings (from the working directory, as a shell reads it, or from the root that the search found), and a dictionary folder in a parent folder, such as the home folder, takes a command by accident.

Alternative: use the root of the Git repository. Rejected: a workspace does not need Git.

### CLI-3. The same sources as the server, and the file of a term

The command builds the sources with the functions that `derive_dictionary` uses: the local folder, the mounts of the configuration files, the knowledge bundles and the intrinsic vocabulary. The limits and the containment rules thus come from the same code.

The loader merges the files of a source into one graph, and the wire type has no file of a statement (`pkgs/server/core/dictionary_walk.mbt`). A write needs the file. Thus the load of the core (`load_workspace_dictionary` in `pkgs/server/core/dictionary.mbt`) gives, with the dictionary of the wire, three more values: each file of the local dictionary folder that it read, with its path, its real path, its text and the IRIs of its subjects (`LocalDictionaryFile`); the replacements of each term; and the IRI of each subject of each graph. The command makes the map from a subject to its file from these values. The server function `inspect_workspace_dictionary` gives only the wire type, as before, so the wire does not change. A term whose statements are in two files, or in a file that is not Turtle, or in a source that is not the local folder, cannot be written, and the command says why.

Alternative: read the Turtle files of the local folder a second time in the command, as the first version of this design said. Rejected in the implementation: a second read can give a text that is different from the text that the loader parsed, and the limits and the containment rules of the loader then need a second implementation.

Alternative: put the file of each statement in the wire type. Rejected for this change: it changes the contract of the server for a need that only the command has.

### CLI-4. A write adds statements and keeps one canonical form

The agent records the term of the example:

```console
$ mission-control dictionary alias Stage "workflow node"
alias  Stage  <https://mission-control.local/ns/delivery#Stage>  .mission-control/dictionary/delivery-model.ttl
```

Before the command, the file has this block. The text shows the idea; the Turtle writer fixes the layout.

```turtle
@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
@prefix delivery: <https://mission-control.local/ns/delivery#> .

delivery:Stage a rdfs:Class ;
  rdfs:comment "A place where a work item is. A stage maps to a state of an OKF register."@en ;
  rdfs:label "Stage"@en ;
  skos:altLabel "workflow state"@en .
```

After the command, the last line is `skos:altLabel "workflow node"@en, "workflow state"@en .` and each other line of the file is the same.

The canonical form of a file is the output of `serialize_turtle` for the statements of the file, with the prefix declarations of the file first and then the standard prefixes of the dictionary (`dictionary_prefixes()` in `pkgs/server/core/intrinsic_vocabulary.mbt`) that the file does not declare. The writer gives one text for one set of statements, sorts the statements, and groups them by subject. Thus a change to one term changes only the lines of that term.

The command parses a file with the base IRI that the loader gives to it ([Context](#context)), and gives the same base IRI to the function that reads the prefix declarations. A relative reference such as `<#stage>` thus becomes the IRI that `show` and the server already give for the term. The canonical form has that IRI in full and no `@base` declaration, so `format` does not change the IRI of a term.

The diagram [Steps of a write](#steps-of-a-write) gives the order of the steps for the example, and the list after it gives the rule of each step.

#### Steps of a write

```mermaid
sequenceDiagram
  participant U as Agent
  participant C as Command
  participant K as Pure core
  participant F as File port
  U->>C: dictionary alias Stage "workflow node"
  C->>F: read the dictionary sources
  F-->>C: texts and problems
  C->>K: resolve the term, check the labels
  K-->>C: one term, in delivery-model.ttl
  C->>K: parse the file, add the statement
  K-->>C: new statements, new text
  C->>K: is the old text in the canonical form?
  K-->>C: yes
  C->>K: parse the new text, compare the statements
  K-->>C: equal
  C->>F: resolve the real paths
  F-->>C: inside the workspace root
  C->>F: read the file again, then replace it in one step
  F-->>C: done
  C-->>U: record or line, exit 0
```

The rules of the steps:

- **A problem stops a write.** A file with a syntax error can hide a label, so the check of the labels is not safe. The cost: a mounted dictionary with an error also stops a write to the local folder, until the mount is correct or removed.
- **A write adds.** `add` and `alias` only add statements. `deprecate` adds `owl:deprecated true`. With `--replaced-by` it also replaces the `dcterms:isReplacedBy` statements of the term, which is the only removal. With no `--replaced-by` it keeps the replacement that the term has, so a second run with fewer options loses nothing. This is different from `merge_local_concept_turtle`, which removes each statement of the subject. The server function does not change in this change.
- **No change, no write.** When the file already has each statement, the command writes nothing and exits with 0. This is true also for a file that is not in the canonical form.
- **A file that is not in the canonical form is refused.** A rewrite removes comments and changes each line. The command names `mission-control dictionary format`, so the loss of a comment is a separate and visible step. Line ends of CRLF do not count as a difference for `add`, `alias` and `deprecate`, because a checkout on Windows can give them, and the write gives LF. `format` and `format --check` compare the bytes: a file with CRLF line ends is not canonical there, so `--check` names it and `format` writes it. An adversarial review found that `--check` said "unchanged" for a file that `format` then wrote.
- **A declaration that no statement uses does not count.** The canonical form has a declaration only for a prefix that a statement uses. So the command takes from a file only the declarations that its statements use, and then adds the prefixes of the dictionary with a different name. Without this rule, a file with `@prefix skos: <https://unused.example/> .` and the SKOS IRIs in full gave a text that the command refused as not verified: the unused declaration kept the name `skos` from the prefix of the dictionary in the first text, and a reader of that text gave the name back.
- **The command reads its own output.** It parses the new text and compares the statements with the statements that it intended to write. A difference is a defect of the writer, and the command stops before the write.
- **The file stays in the workspace.** The command resolves the real path of `.mission-control`, of the dictionary folder, of each folder of the file path and of the file, as `App::add_dictionary_concept` does (`pkgs/server/operations.mbt:1056`).
- **The replacement is one step, with the permissions of a shared file.** The command writes a new file next to the old one and renames it, with `write_config_file` (`pkgs/server/files.mbt`), which gives `0o644`. A dictionary file is in a repository and has no secret, so the `0o600` of `write_private` is wrong for it: a second user or a build account then cannot read the file. On Linux and macOS, `write_config_file` sets the rights of the new file with `chmod` before the rename, as `make_private_folder` does for a folder. The rights that the function gives to `open` are not sufficient, because the mask of the process (`umask`) removes rights from a new file: with the mask `077` the file had `0o600`. An adversarial review found this. The new file is private while the function writes it, so a test with each mask sees that the function set the rights. `make_shared_folder` does the same for a new folder, with `0o755`. A folder that exists keeps its rights, because a team can have given it other rights on purpose.
- **A second writer is a conflict.** Before the rename, the command reads the file again. When the text is different from the text that it parsed, or a new file now exists, the command keeps the file and stops with exit code 1 and an `error` record. This makes the time in which a second writer can lose a change small. It is not a lock.

`format` uses the same steps with no new statement. It is the sixth command, and the owner asked for five. It is necessary because a person writes the classes, the properties and the mappings by hand, and because the refusal above needs a way out. `format --check` writes nothing and gives exit code 1 for a file that is not in the canonical form. Two files are refused: a `FILE` that does not exist is a usage error (exit code 2), and a file with no statement gives exit code 1, because its canonical form is an empty file, and the command does not replace the notes of a person with nothing.

Alternative: rewrite each file on each write, with no refusal and no `format`. Rejected: the first command on a file that a person wrote removes its comments without a warning, and makes a diff of the full file in a pull request about one term.

Alternative: edit the text of the file in place and keep the comments. Rejected: it needs a Turtle writer that keeps the layout, which the RDF library does not have, and two writers can disagree.

### CLI-5. IRI of a new concept

`add` uses `--iri`, or the namespace of the one concept scheme of the target file and the slug of the label, or `https://mission-control.local/dict/` and the slug. The slug is the rule of the server (`slug_of` in `pkgs/server/core/urn.mbt`), and `-2`, `-3` follow for an IRI that has statements. With a scheme, the command also adds `skos:inScheme`.

Thus `mission-control dictionary add "Wave plan" --definition "..." --file artifact-kinds.ttl` gives `kind:wave-plan` in the scheme, and an `add` with no `--file` gives a concept of `local.ttl` with the IRI that the server gives.

`add` makes a concept only. A class or a property needs a domain, a range and a place in the model, which a person decides in the file.

### CLI-6. Exit codes and records

The codes follow `cli/exit-codes`: 0 for success, 1 for a failure, 2 for a usage error.

| Result | Code |
| --- | --- |
| The command did its work, or the change was already there | 0 |
| An audit with no finding, with one or more Markdown files | 0 |
| An audit with a finding | 1, with no `error` record |
| `format --check` with a file that is not in the canonical form | 1, with no `error` record |
| An audit with no Markdown file, with a file that it cannot read, or with an entry below a path whose real path is outside the workspace root | 1, with an `error` record |
| A load problem, a term that does not match, a label that is taken, a file that is not in the canonical form, a file of a write outside the workspace root, a conflict with a second writer, a file of `format` with a syntax error or with no statement | 1, with an `error` record |
| No dictionary folder in the workspace root, no path for an audit, a path of an audit that does not exist or is outside the workspace root, a `FILE` of `format` that does not exist, a blank label, a bad `--file` | 2 |

An audit with no Markdown file gives 1, because a check that reads nothing must not pass.

A label, a definition, a non-preferred label and the text that names a term have the type `DictionaryText` of the core. Its constructor refuses a blank text and removes the space at the ends. The request makes the value and an edit takes it, so a blank text is always a wrong use of the command, with the code 2, and no function checks it a second time. A code review found the first version: the request and the edit each had the check, and an edit with a blank label gave the code 1.

The requirement `Output streams` of `cli/jsonl-output` says that a command that fails writes an `error` record as the last line. Two results with exit code 1 are not failures of the command: the findings of an audit and the result of `format --check`. The command did its work, and the code 1 is the answer. Their last record is `dictionary.audit` or the last `dictionary.write`. Each other exit with 1 ends with an `error` record, so a script that reads the last line knows which of the two it has. A usage error (exit code 2) writes the usage to standard error and no record, as the other commands do.

The records are `dictionary.term`, `dictionary.write`, `dictionary.finding`, `dictionary.audit` and `dictionary.problem` ([cli/jsonl-output](specs/cli/jsonl-output/spec.md)). The change adds them to the requirement `Record types`. Four choices:

- A finding has the field `file`, not `path`, because the requirement `Document fields` gives `path` with `bundle` to a document of a knowledge bundle. A Markdown file of an audit is in no bundle. The change makes this limit explicit in `Document fields`.
- The change of a write is a union in the wrapper form of `CODING_STANDARDS.md` (section 1, the rule for a discriminated union in JSON): `"change":{"Alias":{"iri":"...","label":"Stage","alt_label":"workflow node"}}`. The first version had a flat field `action`, which is the discriminator field that the standard forbids. The cases are `Add`, `Alias`, `Deprecate` and `Format`, and `Format` has `canonical`, the state of the file when the command read it. With `--check`, `changed` is `false` and `canonical` gives the answer.
- A problem of the load or of the walk is a record of its own, as `workspace.source.problem` is, and the command continues. The `error` record then ends the output.
- A value of a fixed set is the name of its case, such as `"NonPreferred"`, which is the form of the contracts for a case with no fields.
- A finding has `preferred` and `preferred_iri` together, or none of the two. The schema states this with `dependencies`, and the reader of the record refuses a record with one of the two.

### AUD-1. One audit function with line numbers

The server and the command must give the same answer, so they use one function. The function takes the terms and a list of documents, each with a path and lines, and gives each occurrence with its line number. The input is a type of the core that is made from the vocabulary terms, not the wire type, so the wire does not change. The diagram [Data flow of the audit](#data-flow-of-the-audit) shows the two callers.

#### Data flow of the audit

```mermaid
flowchart LR
  D[Dictionary files] --> L[Loader of the core]
  L --> T[Terms with labels and replacements]
  M[Markdown files of the paths] --> A
  I[Intent documents of the server] --> A
  T --> A[Audit function of the core]
  A --> O[Occurrences: file, line, label, preferred term]
  O --> C[Command: each occurrence, text or JSONL]
  O --> S[Server: first occurrence for each document and label]
  S --> P[Dictionary profile and scores]
```

The line of an occurrence has the type `LineNumber` of the core, which starts at 1. The audit counts the lines from `LineNumber::first()`, and the `dictionary.finding` record has the same type. So the command writes each occurrence as a record, and the total of `dictionary.audit` is the number of the finding records. A code review found the first version: the occurrence had an integer, the command parsed it for the record and left out an occurrence that it could not parse, but counted it.

The command reports each occurrence, because a person corrects each line. The server keeps the first occurrence for each document and label, which is what it reports now. Thus the findings and the scores of the dictionary profile (`pkgs/server/core/dictionary_profile.mbt`) do not change for a dictionary that has no `dcterms:isReplacedBy` statement.

The matching rule does not change: lower case for ASCII letters, a substring search, labels of two or more characters, and no finding for a non-preferred label when the line has the preferred label. Its limits are known:

- It finds a label inside a longer word and inside a code block, a link or a file name.
- It skips a line that has the preferred label for a different reason.

For the example, the audit finds the old word:

```console
$ mission-control dictionary audit docs/guides
docs/guides/web-ui.md:41: 'workflow state' is a non-preferred label. Use 'Stage'.
1 finding in 12 files
```

Alternative: add word limits and skip code blocks now. Rejected for this change: the server results and the scores of open workspaces change, and the trial of the draft check has not yet shown how many findings are false. The trial gives the data for that decision.

### AUD-2. Replacement of a deprecated term

`skos:related` says that two concepts have a link. It does not say that one replaces the other. `deprecate --replaced-by` thus writes `dcterms:isReplacedBy`, and the vocabulary projection of the RDF library gives the replacements of a term. The audit uses the replacement, then the first `skos:related` link, so a dictionary from before this change gives the same suggested term.

`--replaced-by` is optional, because a term can be wrong with no term that replaces it. The command then reports the deprecated label with no preferred term. The server keeps its rule and gives the deprecated concept itself.

The replacement must be one term of the dictionary that is not deprecated and is not the term itself. The command does not follow a chain of replacements.

### AUD-3. Paths and containment of an audit

An audit reads files that the user names, so it needs the rule that the loader has for the dictionary files: no read outside the workspace root.

| Entry | Rule | Result |
| --- | --- | --- |
| A `PATH` of the command line | Relative paths are from the workspace root ([CLI-2](#cli-2-workspace-root)). The path must exist, and the path and its real path must be inside the root. | Usage error, exit code 2 |
| A folder or a Markdown file that the walk reaches below a `PATH` | Its real path must be inside the real path of the root. | The command skips the entry, writes a problem that names it, reports the other files, and exits with 1 |

The two results are different for a reason. A wrong `PATH` is an error of the caller, and the command can say so before it reads a file. A link below a correct path is a property of the tree: the caller did not name it, and the other files are still worth a report. The loader gives the same result for a dictionary file that links out of the workspace (requirement `Sources of the dictionary commands`). A link to a place inside the root is permitted.

The cost is one real-path request for each folder and each Markdown file of the walk.

Alternative: stop the audit with exit code 2 at the first link out of the root. Rejected: one link in a large tree then hides each finding, and the exit code says that the arguments are wrong when they are not.

### RDF-1. Prefix declarations and stable text in the RDF library

The canonical form needs these properties of `moonrockz/rdf`, which [rdf/core](specs/rdf/core/spec.md) now states. The review found that the writer does not have three of them ([Context](#context)), so this change corrects the library.

| Property | State of the code | Change |
| --- | --- | --- |
| Prefix declarations of a document | No function gives them. | A new function gives the declarations, with an optional base IRI for a relative namespace. `parse_turtle` does not change. |
| Declarations in the order of the list | First use decides the order. A new triple that uses `skos:` before `kind:` thus moves two lines at the top of a file. | The writer goes through the list and writes each prefix that a triple uses. |
| One triple, one line | A repeated triple is written two times. A file that states one triple two times then parses to one statement, but the text of the writer for the input list has it two times. | The writer removes repeated triples after the sort, and uses the first entry of a repeated prefix name. |
| One text for each order of the input | The writer sorts. | No change; a law proves it. |
| A fixed point | A blank node label that starts with `-` gives a text that the reader refuses. | `BlankNodeId` refuses the label. A law proves the fixed point with blank nodes and with literals that need an escape. |
| Statements in the order of their characters | The writer sorted with the default order of a text, which puts a shorter text first. `kind:spec` was thus before `kind:proposal`, and `rdfs:comment` before `rdf:type`. | The writer has its own order: the subjects, the predicates and the objects in the order of their characters, an IRI before a blank node, and `rdf:type` first as `a`. |
| Boolean as a word | The writer wrote `"true"^^xsd:boolean`. | The writer writes `true` and `false` as words, which Turtle reads as the same literal. |
| `xsd:string` as a plain literal | The writer wrote `"a"^^xsd:string` as `"a"`, but sorted and counted it as a different statement from the plain `"a"`. The text then had `"a", "a"`, and a second write of its statements gave a different text. | The writer makes the `xsd:string` literal a plain literal before the sort, so the two are one statement in the place of the plain literal. An adversarial review found this. |

The laws are in `tests/rdf-laws/` and the scenarios are in `tests/rdf-acceptance/`. `BlankNodeId` is a public constructor, so the change of its rule is a breaking change of the library for a caller that made such a label; no caller in this repository does.

The first version of this design kept the order of the writer, which sorted by length first, with the reason that a different order changes each file that the server wrote. The implementation changed this decision. The seven files of the project data dictionary are written by hand and read in pull requests, and in the order by length a reader cannot find a term: the blocks of `kind:code`, `kind:test` and `kind:issue` come before `kind:design`, and the type of a term is in the middle of its block. The dictionary files are a format on disk from this change on, so the order is cheaper to correct now than after the files exist in other repositories. The cost: the first write of the server to a `local.ttl` from before this change puts its blocks in the new order, which is a difference of lines in one commit and not of meaning, because the server reads the file as statements. `mission-control dictionary format` makes the same change on request. This is a change of the text that `serialize_turtle` gives, so it is a breaking change of the library for a caller that compares the text.

The order of the declarations changes the text that the server writes for `local.ttl` only when the first use was in a different order from the list. The server reads that file as statements, so the change is a difference of lines in one commit, not of meaning.

### SKILL-1. A skill without an agent

`domain-language` is a skill and has no agent file, because an agent uses it inside a conversation and does not start it with a new context. The wrappers are the six files `.claude/`, `.cursor/`, `.gemini/`, `.github/`, `.grok/` and `.opencode/skills/domain-language/SKILL.md`, with the text of the wrapper of `delivery-manager`. Codex, Antigravity and Muse read `.agents/skills/`.

`AGENTS.md` gets a row in `Read on demand`, a section with a table of three columns for the nine agents, and the rule that this repository has no `CONTEXT.md`. The baseline check `agent-routing` accepts a row that names only a skill (`checks/baseline/agent-routing/fixtures/routes.feature`).

The skill has these parts: when to use it, the method (challenge, make precise, test with scenarios, compare with the code), the commands, the rules for the labels of [DICT-6](#dict-6-rules-for-the-labels), and where a decision goes. A user can have a personal skill that tells an agent to write `CONTEXT.md` and ADR files. The rule in `AGENTS.md` wins in this repository, and the owner changes the personal skill after the merge.

The code review gets one item in section 7 of its checklist. The reviewer does not run the audit; the item is about a new term in a diff.

### CHECK-1. Draft check that runs the command

`checks/drafts/term-audit/check.mbtx` runs `moon run -q apps/cli -- dictionary audit --root <folder> --format jsonl <paths>` as a process, reads the records, and prints each finding and a total for each term. The mise tasks already run a tool from source in this way (`moon run -q apps/tools`, in `.config/mise/config.toml`).

The check always gives `--root` to the command: the folder of its own `--root FOLDER`, or the working directory. The process of `moon run` starts in the repository, so without `--root` the command reads the dictionary of the repository for each folder. The default paths are `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills`, `docs/guides` and `openspec/specs`. The check gives the command only the paths that exist in the folder, because the command stops with a usage error for a path that does not exist ([AUD-3](#aud-3-paths-and-containment-of-an-audit)), and a fixture or a different repository does not have each of them. With none of the paths, the check exits with 1 and runs no audit.

The fixtures are two workspace roots in the repository:

```text
checks/drafts/term-audit/fixtures/
  term_audit.feature
  with-finding/
    .mission-control/dictionary/terms.ttl    Stage, with the non-preferred label "workflow state"
    SOFTWARE_FACTORY.md                      preferred labels only
    docs/guides/flow.md                      one line with "workflow state"
  clean/
    .mission-control/dictionary/terms.ttl
    SOFTWARE_FACTORY.md
    docs/guides/flow.md                      preferred labels only
```

A fixture has no `AGENTS.md`, because some agents read each `AGENTS.md` of a folder tree as instructions. The feature file tests the pure parts with texts: the arguments, the choice of the paths, and the reading of the records. Two tests run the check on the two folders through the real command.

The check is a draft and is not in `mise run validate`. It exits with 1 while the repository has findings, which is correct for a trial. The README of the check records the number of findings for each term at the commit of the trial. A later change corrects the words or the labels, and then proposes the move to the baseline.

Alternative: write the audit again in the script. Rejected: two audits give two answers.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The substring search reports a label inside a longer word or in a code block. | Each reported label has two or more words ([DICT-6](#dict-6-rules-for-the-labels)). The check is a draft, and its trial counts the false findings before any gate uses it. |
| A framework changes its words, and a mapping becomes wrong. | Each scheme has `dcterms:source`, the tables above have the date of the read, and the first task group reads the documentation again. A wrong mapping gives no audit finding, so it cannot stop work. |
| The server and the command write one file at the same time, and one change is lost. | The replacement is one step. The command reads the file again before it, and a difference is a conflict with exit code 1. A lock between two processes is not in this change, so a write between the second read and the rename is still lost. |
| `BlankNodeId` now refuses a label that starts with `-`, and a document that an older version accepted is refused. | Turtle, N-Triples and N-Quads do not permit such a label, and the W3C conformance suites of the library run in `mise run test:rdf-conformance`. |
| An audit resolves the real path of each folder and each Markdown file, which costs time on a large tree. | The walk skips hidden folders, `node_modules`, `_build` and `target`. The trial of the check measures the time for this repository. |
| `format` removes the comments of a file. | No other command rewrites such a file. The message of the refusal names `format`, and the documentation of the command says that comments go to `rdfs:comment`, `skos:note` or `skos:scopeNote`. |
| A mounted dictionary with an error stops each write to the local folder. | The command prints the problem with its file. This repository has no mount. |
| The fixed point of the Turtle text fails for an input that the law does not make. | The command parses its own output and compares the statements before each write ([CLI-4](#cli-4-a-write-adds-statements-and-keeps-one-canonical-form)), so a defect of the writer stops a write and does not damage a file. The dictionary files of this change have no blank node. |
| The new files give Prose Term Audit findings and lower scores for the live OpenSpec changes of this repository when a user opens it in Mission Control. | This is the intended result of the audit. The trial of the check gives the list of the words to correct. |
| The check builds the CLI from source, which takes time on the first run. | The check is a draft and runs on request only. |
| The delivery model is written before the code that uses it. | The other changes of the campaign change the file with the code. The model has no instance yet, so a change costs one file. |

## Migration Plan

1. The RDF library and the pure core get the new functions. No caller changes its result: the server audit keeps its findings for a dictionary without `dcterms:isReplacedBy`.
2. The contracts get the noun, and `mise run web:bundle` makes `pkgs/server/ui/bundle.mbt` again, because the web UI uses the contracts.
3. The command arrives. No existing command changes.
4. The dictionary files arrive, written with the command and with `format`. Then `CONTEXT.md` goes, and `SOFTWARE_FACTORY.md` and `AGENTS.md` point to the dictionary, in one commit, so that no commit has two sources or no source.
5. The skill, the wrappers, the item of the code review and the draft check arrive.

Rollback: revert the commits. No stored data changes its format. A dictionary file with `dcterms:isReplacedBy` is valid for the older server, which ignores the statement and reports the deprecated term with itself as the suggested term.

## Open Questions

- **The term `Run`.** The owner decided that a run is the record of the work on a work item ([DICT-2](#dict-2-rdfs-classes-for-the-model-skos-schemes-for-the-lists)). `openspec/specs/app/runs/spec.md` says that a run is a piece of work in flight: an OpenSpec change, a campaign, a spike or a branch in no flow. The dictionary has no class `Run` yet. The change of the campaign that adds the types of the delivery model adds it and its link to `Work item`.
- **A type for a new concept.** `add` cannot give a concept a second type, so a new artifact kind needs an edit by hand ([DICT-2](#dict-2-rdfs-classes-for-the-model-skos-schemes-for-the-lists)). An option such as `--type` is possible when the dictionary gets more typed schemes.
- **A preferred label in two files.** `add` refuses a preferred label only when the target file has it, so that two schemes can have one label ([DICT-4](#dict-4-one-mapping-scheme-for-each-framework)). An `add` with no `--file` thus makes a second term in `local.ttl` for a label that a scheme file has. The trial of the skill showed this. The skill tells an agent to run `show` before `add`. A later change can make `add` name the other term.
- **Hidden labels in `show`.** `show TERM` does not match a `skos:hiddenLabel`, so `show PR` does not find `Pull request`. A later change can add the match with no change to the files.
- **Other files of `.mission-control/`.** When a user opens this repository as a workspace, the server can write other files in `.mission-control/`, such as the comments. This change does not decide if the repository commits or ignores them.
- **Promotion of the check.** The trial gives the number of findings. The owner then decides between a correction of the guidance and a smaller list of non-preferred labels.

[^openspec]: OpenSpec, <https://github.com/Fission-AI/OpenSpec>: `docs/concepts.md`, `docs/getting-started.md` and `README.md`. Read two times on 2026-12-10. The glossary has "Delta spec". The text "spec deltas" is in one sentence of `docs/concepts.md`, and "spec delta" is not a term of the glossary.
[^bmad]: BMAD Method, <https://github.com/bmad-code-org/BMAD-METHOD> and <https://docs.bmad-method.org/>: the pages `start/how-bmad-works`, `plan/write-a-prd`, `plan/design-ux-and-architecture`, `plan/plan-an-epics-stories`, `build/review-a-change` and `reference/ticket-tree`. Read two times on 2026-12-10.
[^lid]: Linked-Intent Development, <https://github.com/jszmajda/lid>: `README.md` and `docs/high-level-design.md`. Read two times on 2026-12-10.
[^speckit]: Spec Kit, <https://github.com/github/spec-kit> and <https://github.github.io/spec-kit/>: `README.md`, `spec-driven.md` and `templates/tasks-template.md`. Read two times on 2026-12-10.
