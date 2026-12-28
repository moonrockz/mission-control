# Changelog

All notable changes to `moonrockz/mission-control` are listed here, newest first.
Versions follow [Semantic Versioning](https://semver.org); while the version
is 0.x, a minor release can contain breaking changes.

<!-- git-cliff: end of header -->

## [0.20.0] - 2026-12-28

Try Mission Control offline with the **Orbit Calendar** demo. When you're ready to use your own repository, review the proposed setup and its links to products before applying changes.

In **Delivery**, follow work from a roadmap to a milestone and its GitHub issues. You can map an existing GitHub milestone or review and create one from Mission Control. You can also link GitHub without a directory record and sign out of a single browser.

Run `mission-control ledger check` to find damaged private records. Preview a repair before applying it, and keep the repair ID if you need to undo it.

**Try upcoming changes alongside stable.** Browse [releases by channel](https://moonrockz.github.io/mission-control/releases/) and run `mission-control desktop install --channel insiders`. Insiders keeps separate private records, but both installations can change files in the same workspace. Use a branch or backup when testing changes to shared files.

### ⚠️ Breaking changes

- **Teams using Moonrockz standards** should explicitly select version `0.2.0` for the governance, DRY trial and suite artifact catalogs. If you use the old domain, change the prefix to `https://moonrockz.github.io/` while preserving each path and fragment. Update local mappings, the lock file and the snapshot together. Leave historical evidence unchanged. See [Upgrade Moonrockz identifiers](https://github.com/moonrockz/mission-control/blob/v0.20.0/docs/guides/domain-terms.md#upgrade-moonrockz-identifiers) ([#303](https://github.com/moonrockz/mission-control/pull/303)).

### 🚀 Features

- *(web)* Remember sidebar names across perspectives by @DamianReeves
- *(setup)* Review local repositories and explore Orbit Calendar by @DamianReeves
- *(site)* Follow one idea on the front page by @DamianReeves
- *(web)* Show each fact once in Home and Review by @DamianReeves
- *(web)* Rename Decision & DRY to Delivery checks and show the results first by @DamianReeves
- *(site)* Say what is checked at each stage of the front page by @DamianReeves
- *(release)* Publish manual insiders and dev builds per target by @DamianReeves
- *(web)* Reorder sidebar destinations and open the catalog as Linked Data by @DamianReeves
- *(openspec)* Trace optional user journeys through both design schemas by @DamianReeves
- *(setup)* Resolve and review Project links to Products by @DamianReeves
- *(home)* Give setup and tracked activity independent panels and keep setup in context by @DamianReeves
- *(accounts)* Link GitHub without a directory record and sign out of one browser ([#289](https://github.com/moonrockz/mission-control/pull/289)) by @DamianReeves
- *(planning)* Show roadmaps and milestone work in Delivery and read GitHub milestones ([#290](https://github.com/moonrockz/mission-control/pull/290))
- *(planning)* Create a GitHub milestone from a Mission Control milestone ([#293](https://github.com/moonrockz/mission-control/pull/293)) by @DamianReeves
- *(release)* Complete insiders fast-track checks, desktop channels, and guides ([#291](https://github.com/moonrockz/mission-control/pull/291)) by @DamianReeves
- *(ledger)* Check, repair, and recover damaged private ledger records ([#297](https://github.com/moonrockz/mission-control/pull/297)) by @DamianReeves
- *(knowledge)* [**breaking**] Share Rego helpers and adopt suite standards for the software factory ([#303](https://github.com/moonrockz/mission-control/pull/303)) by @DamianReeves
- *(site)* Show recent releases and a filterable timeline by channel ([#304](https://github.com/moonrockz/mission-control/pull/304)) by @DamianReeves
- *(release)* Verify signed macOS smoke results for existing Insiders builds ([#305](https://github.com/moonrockz/mission-control/pull/305)) by @DamianReeves
- *(release)* Target the upcoming application version in Insiders builds ([#309](https://github.com/moonrockz/mission-control/pull/309)) by @DamianReeves

### 🐛 Bug fixes

- *(web)* Show only the result of the open change in Delivery checks by @DamianReeves
- *(site)* Align the story with the workflow and show Home at phone width by @DamianReeves
- *(web)* Keep inspector tabs readable with wider fonts and shorten the Home guide by @DamianReeves
- *(site)* Wrap enlarged checklist text and keep the story within narrow screens by @DamianReeves
- *(ci)* Declare fast-track runners for the platform budget check by @DamianReeves
- *(web)* Keep Delivery check tabs visible on narrow screens by @DamianReeves
- *(ci)* Account for the Pages homepage test in local coverage by @DamianReeves
- *(site)* Publish the homepage from main with stable documentation ([#286](https://github.com/moonrockz/mission-control/pull/286)) by @DamianReeves
- *(home)* Keep keyboard focus visible in a short navigation strip by @DamianReeves
- *(ci)* Reuse cached Scala dependencies in smoke tests ([#301](https://github.com/moonrockz/mission-control/pull/301)) by @DamianReeves
- *(release)* Refresh the channel index after each desktop upload ([#302](https://github.com/moonrockz/mission-control/pull/302)) by @DamianReeves

### ⚡ Performance

- *(hooks)* Check only staged MoonBit formatting before commit ([#300](https://github.com/moonrockz/mission-control/pull/300)) by @DamianReeves
- *(test)* Reuse repository projections during OpenSpec validation ([#311](https://github.com/moonrockz/mission-control/pull/311)) by @DamianReeves

### 🚜 Refactoring

- *(release)* Move Insiders attestation verification into a MoonBit task ([#307](https://github.com/moonrockz/mission-control/pull/307)) by @DamianReeves
- *(release)* Share fast-track reporting across early and final checks ([#310](https://github.com/moonrockz/mission-control/pull/310)) by @DamianReeves

### 📚 Documentation

- *(spec)* Define sidebar preferences and guided repository setup by @DamianReeves
- *(spec)* Archive sidebar names and repository setup by @DamianReeves
- *(openspec)* Propose a front page that follows one idea by @DamianReeves
- *(openspec)* Propose calmer Home and Review views by @DamianReeves
- *(openspec)* Shorten the requirements for calmer views by @DamianReeves
- *(openspec)* Name the screen Delivery checks by @DamianReeves
- *(guides)* Show the calmer Home, Review and Delivery checks by @DamianReeves
- *(site)* Refresh the Review pictures with the corrected inspector tabs by @DamianReeves
- *(openspec)* Record verification of the front page by @DamianReeves
- *(openspec)* Propose a fast track for insiders and dev builds by @DamianReeves
- *(openspec)* Isolate branch builds and preserve fast-track identity by @DamianReeves
- *(web)* Update the People, Review and connection guides for the new sidebar by @DamianReeves
- *(spec)* Record verification of the revised sidebar order by @DamianReeves
- *(openspec)* Sync and archive the journey guidance for both schemas by @DamianReeves
- *(openspec)* Link the issue retry to the shared Moonbase guide by @DamianReeves
- *(setup)* Specify Home navigation and Project associations by @DamianReeves
- *(openspec)* Sync and archive the independent homepage requirement ([#287](https://github.com/moonrockz/mission-control/pull/287)) by @DamianReeves
- *(openspec)* Archive Home and Project setup requirements by @DamianReeves
- *(setup)* Keep Home and project commands within guide limits by @DamianReeves
- *(site)* Add pictures of Sign out and the Individual review ([#292](https://github.com/moonrockz/mission-control/pull/292)) by @DamianReeves
- *(planning)* Record delivery of GitHub milestone support ([#298](https://github.com/moonrockz/mission-control/pull/298)) by @DamianReeves
- *(factory)* Keep GitHub Actions logic in tested task scripts ([#306](https://github.com/moonrockz/mission-control/pull/306)) by @DamianReeves

### 🧪 Testing

- *(web)* Wait for the demo copy review before applying setup by @DamianReeves
- *(account)* Wait for disconnect review before changing the account via CLI by @DamianReeves
- *(home)* Measure the current toolbar after a viewport change by @DamianReeves
- *(home)* Wait for Today focus before repository setup by @DamianReeves
- *(launch)* Capture Git output to protect concurrent test results by @DamianReeves
- *(improvements)* Isolate draft recovery from trigger poll deadlines ([#296](https://github.com/moonrockz/mission-control/pull/296)) by @DamianReeves
- *(web)* Avoid refocusing Review before opening Delivery checks ([#308](https://github.com/moonrockz/mission-control/pull/308)) by @DamianReeves
- *(launch)* Share the scenario limit across concurrent feature groups ([#312](https://github.com/moonrockz/mission-control/pull/312)) by @DamianReeves

### 🏗️ Build and CI

- *(pr)* Adopt shared UI screenshots check from moonbase ([#295](https://github.com/moonrockz/mission-control/pull/295)) by @DamianReeves

### ⚙️ Maintenance

- *(web)* Align the document actions on a phone and in Zen by @DamianReeves
- *(ci)* Scope static site image assets to site checks ([#294](https://github.com/moonrockz/mission-control/pull/294)) by @DamianReeves
- *(ci)* Validate knowledge documents without running application builds ([#299](https://github.com/moonrockz/mission-control/pull/299)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.19.0...v0.20.0

## [0.19.0] - 2026-12-16

Open **Roadmap** to see milestones in order, review the work behind each one and record whether it met its conditions. An agent can suggest links for you to review. Use `mission-control planning list` to read plans from the CLI.

From **Today** or **Plan**, choose **Track issue** to turn a GitHub issue into an OpenSpec proposal or link it to an existing one. Review the draft before handoff and follow the issue privately on **Today** without changing its assignment.

Link your GitHub account from **Account** or CLI setup and choose whether to save your credentials. Track discussions and failed GitHub Actions attempts through delivery, and link GitHub Projects to a tracked issue. **Assist setup** shows the sources behind each suggestion and lets you choose what to save.

The private workflow ledger now keeps a damaged final record and reports its file and line. If a write stopped partway through, Mission Control saves the unfinished data in the project's private `repairs` folder before removing it from the ledger.

Open **Process** to inspect a workflow and send feedback about a stage. **Home → Today** shows which changes are ready to verify. **Zen** hides surrounding panels, and **Reading** opens Markdown documents with text controls and optional narration.

Teams can now record signed attestations, manage feature flags and track releases by channel. You can opt in to sharing those records through the `__mission-control__` Git branch. Mission Control applies built-in rules to subclasses you declare in RDF while preserving their exact types.

**Upgrade all clients before recording a milestone, workstream or custom effort kind.** Mission Control v0.18.0 and earlier cannot read a workflow ledger or shared journal containing those records. For new work, use `epic` or `campaign` in place of `feature-push`. Existing efforts stay in the ledger.

### ⚠️ Breaking changes

- *(knowledge)* MoonBit callers that build product, dictionary or loaded-workspace records must supply the added fields, and an exhaustive match on an effort kind needs the cases Declared and Unknown. v0.18.0 and earlier cannot read a workflow ledger after the first effort with a declared kind. A link to a registered effort must name its kind. ([#256](https://github.com/moonrockz/mission-control/pull/256))
- *(planning)* The workflow ledger accepts no new effort of the kind `feature-push`. Recorded ones stay valid. v0.18.0 and earlier cannot read a private ledger after the first link or result for a milestone. Public MoonBit enums have new cases. See `add-planning-concepts` for migration steps. ([#268](https://github.com/moonrockz/mission-control/pull/268))

### 🚀 Features

- *(web)* Add Zen, Reading and accessible appearance settings ([#245](https://github.com/moonrockz/mission-control/pull/245)) by @DamianReeves
- *(state-store)* Add dictionary terms, consolidated store core, channel grades, and status RPC by @DamianReeves
- *(attestations)* Add 4-target core, canonical digest, JSONL store, journal publisher, and SSH signer by @DamianReeves
- *(attestations)* Wire CLI commands, JSONL schemas, server RPCs, tool exposure, and acceptance tests by @DamianReeves
- *(release,flags)* Add release channel ledger, feature flags, CLI, RPCs, schemas, and acceptance tests by @DamianReeves
- *(release)* Upgrade release workflow with channels, attestations, protected environment, and post-release verification by @DamianReeves
- *(web)* Add Attestations and Feature Flags Settings tabs with host-side signing confirmation by @DamianReeves
- *(state-store,release)* Upgrade to eventing-git 0.6.1 and wire post-release __mission-control__ writes by @DamianReeves
- *(tools)* Add __mission-control__ journal storage and verified factory migrate by @DamianReeves
- *(work)* Track GitHub issues through reviewed intent and verified delivery by @DamianReeves
- *(work)* Track GitHub Discussions alongside issues by @DamianReeves
- *(work)* Link GitHub Projects to tracked issues by @DamianReeves
- *(work)* Track failed GitHub Actions attempts as independent work by @DamianReeves
- *(factory)* Audit user journeys and review outcomes independently by @DamianReeves
- *(web)* Inspect workflows in Process and return to the same work by @DamianReeves
- *(feedback)* Track accepted outcomes through handoff and return checks by @DamianReeves
- *(web)* Capture feedback and revisit each delivered outcome by @DamianReeves
- *(account)* Preserve instance identity through offline setup upgrades by @DamianReeves
- *(accounts)* Preserve exact GitHub IDs across REST and CLI verification by @DamianReeves
- *(accounts)* Reject stale GitHub link changes and preserve private history by @DamianReeves
- *(accounts)* Bind GitHub CLI reviews to one local client by @DamianReeves
- *(accounts)* Verify GitHub device approvals and temporary tokens with Moon-Lander 0.25.0 by @DamianReeves
- *(accounts)* Save GitHub credentials by consent and recover interrupted changes by @DamianReeves
- *(accounts)* Link GitHub identities from Account and CLI setup by @DamianReeves
- *(accounts)* Integrate GitHub identity linking into wave 1 by @DamianReeves
- *(ci)* Optimize release MTTR, remove flaky timing gates, and add delivery-auditor ([#250](https://github.com/moonrockz/mission-control/pull/250)) by @DamianReeves
- *(knowledge)* [**breaking**] Honor the types that a workspace declares in RDF ([#256](https://github.com/moonrockz/mission-control/pull/256)) by @DamianReeves
- *(accounts)* Define User and map GitHub verification journeys by @DamianReeves
- *(accounts)* Improve GitHub token linking and review recovery by @DamianReeves
- *(account)* Check selected GitHub repository lists for a linked login ([#262](https://github.com/moonrockz/mission-control/pull/262)) by @DamianReeves
- *(account)* Guide GitHub device approval and let users copy the one-time code ([#264](https://github.com/moonrockz/mission-control/pull/264)) by @DamianReeves
- *(setup)* Review source-backed suggestions in Home and the CLI ([#265](https://github.com/moonrockz/mission-control/pull/265)) by @DamianReeves
- *(planning)* [**breaking**] Plan with roadmaps, milestones and workstreams ([#268](https://github.com/moonrockz/mission-control/pull/268)) by @DamianReeves
- *(work)* Plan GitHub issues with `mission-control work plan` or the web UI. Choose a shared Claude Code connection for setup and issue planning in **Settings → Application → Claude Code** or with `mission-control config claude`. ([#269](https://github.com/moonrockz/mission-control/pull/269)) by @DamianReeves

### 🐛 Bug fixes

- *(state-store,release)* Address code review security, quota, schema, and cross-platform findings by @DamianReeves
- *(release,tools)* Harden post-release verification, journal replay conflict detection, quotas, and migration checks by @DamianReeves
- *(work)* Parse failed Actions attempts and group server work providers by @DamianReeves
- *(server)* Show the reason when a server cannot start by @DamianReeves
- *(feedback)* Keep decisions and guidance aligned with responsibility by @DamianReeves
- *(accounts)* Keep identity review open for duplicate names and clarify reuse by @DamianReeves
- *(accounts)* Invalidate pending link state and protect review handles by @DamianReeves
- Address CI test failures and Codex P1 review findings by @DamianReeves
- Dispatch shared journal replay by namespace, enforce exact arch verification, and emit Failed smoke attestations by @DamianReeves
- *(state-store)* Enforce promotion smoke evidence, rule-bound flag attestations, and journal write locking by @DamianReeves
- *(state-store)* Serialize local JSONL writes, match exact CI jobs, measure encoded quotas, and preserve wasm AdapterUnavailable by @DamianReeves
- *(web)* Include the current workflow and stage in feedback by @DamianReeves
- *(state-store)* Restrict CiRunJobRef dispositions, require owner SSH revocations, and reject superseded verification replays by @DamianReeves
- *(release,tools)* Bind CI platform evidence to smoke scope and enforce cross-quarter factory journal conflicts by @DamianReeves
- *(release,server,tools)* Encode release timestamps as strings and enforce exact pending/batch quotas by @DamianReeves
- *(state-store,release,web)* Bind CI evidence chronology to authenticated job metadata and scope governance UI to active project by @DamianReeves
- *(tools,state-store,web)* Recheck merged governance reserve on sync and preserve Linux architecture in smoke verification by @DamianReeves
- *(server,tools,release)* Recheck merged governance quotas on server sync and normalize LinuxArm64 CI platforms by @DamianReeves
- *(state-store)* Enforce promotion eligibility in release ledger fold and restrict smoke waivers to pre-1.0 versions by @DamianReeves
- *(release)* Persist verified smoke evidence from synchronous release.yml jobs by @DamianReeves
- *(release-channels)* Authenticate initial ChannelReleasePublished events and prevent quota test timeout by @DamianReeves
- *(release)* Align release job condition and YAML line length by @DamianReeves
- *(attestations)* Enforce live GitHub admin authority for SSH signatures and scrub private paths across all fields by @DamianReeves
- *(web)* Show pending feedback checks when Today opens by @DamianReeves
- *(web)* Read feedback once while Home opens by @DamianReeves
- *(web)* Keep an opened check while startup finishes by @DamianReeves
- *(release)* Enforce revocation expiry parity in scripts/release.mbtx by @DamianReeves
- *(tools)* Dispatch factory journal replay by stream namespace by @DamianReeves
- *(ledger)* Preserve the last record of a private workflow ledger if it is damaged, uses a newer format or lacks a final newline. Mission Control reports damage, asks you to upgrade for newer formats and adds missing line endings automatically. ([#273](https://github.com/moonrockz/mission-control/pull/273)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive focus modes and sync UI requirements ([#248](https://github.com/moonrockz/mission-control/pull/248)) by @DamianReeves
- Plan the Scala port and shared contract evidence ([#246](https://github.com/moonrockz/mission-control/pull/246)) by @DamianReeves
- *(openspec)* Propose consolidated state store, attestations, channels, and flags by @DamianReeves
- *(web-ui)* Add Settings Attestations and Feature Flags screenshots by @DamianReeves
- *(openspec)* Plan four GitHub work intake journeys by @DamianReeves
- *(openspec)* Sync work intake and archive four GitHub journeys by @DamianReeves
- Record that the vocabulary is open and add planning terms ([#249](https://github.com/moonrockz/mission-control/pull/249)) by @DamianReeves
- *(openspec)* Define the Process and feedback pilot by @DamianReeves
- *(openspec)* Archive Process and feedback pilot after verification by @DamianReeves
- *(openspec)* Propose that Mission Control honors declared subtypes ([#253](https://github.com/moonrockz/mission-control/pull/253)) by @DamianReeves
- *(kb)* Bring the product decisions 0001 to 0025 to main ([#252](https://github.com/moonrockz/mission-control/pull/252)) by @DamianReeves
- *(accounts)* Sync and archive GitHub identity linking by @DamianReeves
- *(accounts)* Put GitHub credential recovery next to linking steps by @DamianReeves
- *(openspec)* Archive honor-declared-subtypes and sync the specs ([#257](https://github.com/moonrockz/mission-control/pull/257)) by @DamianReeves
- *(accounts)* Define sign-in and enrollment for personal and shared instances by @DamianReeves
- *(accounts)* Close shared access and sign-in gaps found in review by @DamianReeves
- *(accounts)* Map independent GitHub reads to product intent and delivery by @DamianReeves
- *(openspec)* Sync and archive completed Home, setup, People and authoring changes by @DamianReeves
- *(openspec)* Propose milestones, workstreams and roadmaps ([#258](https://github.com/moonrockz/mission-control/pull/258)) by @DamianReeves

### 🧪 Testing

- *(tools)* Include local server dependencies in the version bump rehearsal by @DamianReeves
- *(launch)* Measure the hub from another view during a large board load by @DamianReeves
- *(server)* Let the failing program write its own record by @DamianReeves
- *(launch)* Give long scenarios time on a slow Windows runner by @DamianReeves
- *(web)* Wait for dialog and diagram changes and use macOS WebKit keyboard navigation by @DamianReeves
- *(web)* Wait for the closed inspector before the next key by @DamianReeves

### ⚙️ Maintenance

- *(accounts)* Integrate main into the GitHub linking wave by @DamianReeves
- *(accounts)* Integrate the Windows native ledger fix from main by @DamianReeves
- *(accounts)* Integrate GitHub intake and process feedback from main by @DamianReeves
- *(accounts)* Integrate declared subtype proposal from main by @DamianReeves
- Merge origin/main into feat/openspec-attestations-channels-store by @DamianReeves
- *(accounts)* Integrate current main and regenerate the web bundle by @DamianReeves
- *(openspec)* Integrate main after the GitHub linking merge by @DamianReeves
- Merge latest origin/main and regenerate web bundle by @DamianReeves
- Merge origin/main and regenerate web bundle by @DamianReeves
- *(web)* Integrate account changes and regenerate the feedback UI bundle by @DamianReeves
- Merge main and regenerate web UI bundle by @DamianReeves
- *(web)* Integrate GitHub device approval and regenerate the UI bundle by @DamianReeves
- *(web)* Integrate setup suggestions and regenerate the UI bundle by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.18.0...v0.19.0

## [0.18.0] - 2026-12-15

Mission Control 0.18.0 introduces the event-sourced **Workflow Ledger** and rebuildable local history reports, completes the portable software factory standards (`#184`), workflow automation triggers, and workflow improvement loop campaigns, adds guided Home and CLI setup with a shared Config DB and people directory, and separates `moonrockz/okf` into a standalone format library alongside `moonrockz/mission-control-knowledge`.

With the new **Workflow Ledger** (`mission-control ledger`), teams can trace product ideas from discovery and draft refinement through digest-bound ready handoffs without requiring a branch or live run, connect efforts, work items, live runs, pull requests, and release outcomes with project-qualified identities, publish explicitly selected shareable facts to an opt-in Git orphan branch (`workflow-ledger`) with conflict reconciliation, query handoff, progress, outcome, and historical reports from a disposable native SQLite index, and archive eligible completed work with explicit retention holds, verified summaries, trial-rebuild compaction, and restoration.

This release also delivers durable workflow automation triggers with owner controls and recovery, the full **Workflow Improvement Loop** (evidence capture, learnings, bounded trials with automatic rollback, and reviewed promotion across clients), supervised elastic Moon-Lander worker pools (`moon-lander-actors@0.23.0`) with idempotent retries and Diagnostics visibility, a shared **People Directory** with scoped leadership roles, and guided repository skills and software factory setup with `mission-control doctor --fix`.

Teams also gain standalone HTML design preview with revision-bound comments, locked standards bundle installation (`tools-v0.6.0`), report-only DRY source reuse assessments (`mission-control dry`), RACI review routing and actor-independent Rego decision replay (`mission-control decision evaluate` / `decision replay`), redesigned **Home** with resumable setup (`mission-control setup`) backed by a shared instance-local **Config DB**, the canonical **Tool Registry** (`mission-control tool`), opt-in stdio MCP adapter (`mission-control mcp`), read-only **Assist form** suggestions in Products Studio, workspace **Sessions**, durable live workflow runs, product-to-framework intent synchronization, and faster cached product loading and validation.

This release includes breaking MoonBit API changes: callers constructing agent request, provider status, and session summary records must supply the added fields (`#193`; older wire payloads retain their defaults), and knowledge integrations moved from `moonrockz/okf` to the new `moonrockz/mission-control-knowledge` module (`#212`). Reload open web UI pages after upgrading the server.

### ⚠️ Breaking changes

- *(agents)* MoonBit callers constructing agent request, provider status and session summary records must supply the added fields. Older wire payloads retain their defaults. ([#193](https://github.com/moonrockz/mission-control/pull/193))
- *(okf)* Import knowledge integrations from moonrockz/mission-control-knowledge. Only the format API and edit package remain in moonrockz/okf. ([#212](https://github.com/moonrockz/mission-control/pull/212))

### 🚀 Features

- *(agents)* Add five-level workflow model policy and bounded Rego pattern engine by @DamianReeves
- *(workflows)* Add bounded nesting, stage steps, RDF roles, and workflow CLI by @DamianReeves
- *(intent)* Implement product-to-framework intent synchronization by @DamianReeves
- *(runs)* Add durable live workflow runs with event-sourced store and CLI by @DamianReeves
- *(review)* Preview HTML designs and keep comments with the reviewed revision ([#188](https://github.com/moonrockz/mission-control/pull/188)) by @DamianReeves
- *(workflows)* Define and resolve triggers in layered workflow packs by @DamianReeves
- *(server)* Observe run events, files and deadlines with durable replay by @DamianReeves
- *(server)* Bind triggers to live runs and recover durable actions by @DamianReeves
- *(tools,agents)* Add Tool Registry, CLI tool mode, opt-in MCP adapter, and Hosted Non-MCP bridge (Wave A) ([#176](https://github.com/moonrockz/mission-control/pull/176)) by @DamianReeves
- *(standards)* Install local standards bundles and share vocabulary across projects ([#189](https://github.com/moonrockz/mission-control/pull/189)) by @DamianReeves
- *(triggers)* Authorize scoped actions with Moon-Lander 0.21.0 by @DamianReeves
- *(triggers)* Connect the production host and authorized workflow commands by @DamianReeves
- *(web)* Manage triggers and review pending actions across projects by @DamianReeves
- *(rules)* Add read_rule_definition, Definition tab, filter chip, and Problems rule pill ([#190](https://github.com/moonrockz/mission-control/pull/190)) by @DamianReeves
- *(factory)* Trial evidence-based source reuse assessments for MoonBit and Scala ([#191](https://github.com/moonrockz/mission-control/pull/191)) by @DamianReeves
- *(agents)* [**breaking**] Add workspace Sessions and compact prompt controls ([#193](https://github.com/moonrockz/mission-control/pull/193)) by @DamianReeves
- *(workspaces)* Track selected checkouts and load workspace views on demand ([#195](https://github.com/moonrockz/mission-control/pull/195)) by @DamianReeves
- *(standards)* Install shared bundles from pinned Git revisions and packages ([#194](https://github.com/moonrockz/mission-control/pull/194)) by @DamianReeves
- *(agents)* Render rich replies, add keyboard submission and orient hosted sessions ([#196](https://github.com/moonrockz/mission-control/pull/196)) by @DamianReeves
- *(rules,web)* Confine rule scopes, open findings in source, and border Home panels ([#198](https://github.com/moonrockz/mission-control/pull/198)) by @DamianReeves
- *(products,work,web)* Connect products, policies, and personal work sources (Wave 5, #184) ([#199](https://github.com/moonrockz/mission-control/pull/199)) by @DamianReeves
- *(reviews,agents,factory,web)* Route reviews and approvals (Wave 6) ([#200](https://github.com/moonrockz/mission-control/pull/200)) by @DamianReeves
- *(products)* Add read-only Assist form workflow in Products Studio (Wave B) ([#197](https://github.com/moonrockz/mission-control/pull/197)) by @DamianReeves
- *(agents,products,web)* Align Studio Assist parity, form labels, and session provenance ([#204](https://github.com/moonrockz/mission-control/pull/204)) by @DamianReeves
- *(decisions,web,cli,trials)* Explain and replay decisions with cross-language trials ([#203](https://github.com/moonrockz/mission-control/pull/203)) by @DamianReeves
- Guide setup from Home and the CLI with a shared Config DB ([#205](https://github.com/moonrockz/mission-control/pull/205)) by @DamianReeves
- *(factory)* Scope verification to the delivery intent ([#208](https://github.com/moonrockz/mission-control/pull/208)) by @DamianReeves
- Guide first use and connect Account, teams and Product Studio ([#210](https://github.com/moonrockz/mission-control/pull/210)) by @DamianReeves
- *(improvements)* Capture and review workflow evidence by @DamianReeves
- *(improvements)* Review learnings and draft improvement plans by @DamianReeves
- *(server)* Adopt supervised elastic Moon-Lander worker pools ([#213](https://github.com/moonrockz/mission-control/pull/213)) by @DamianReeves
- *(diagnostics)* Show supervised worker and process activity ([#216](https://github.com/moonrockz/mission-control/pull/216)) by @DamianReeves
- *(factory)* Add performance auditor and performance reviewer skills and agents ([#215](https://github.com/moonrockz/mission-control/pull/215)) by @DamianReeves
- *(improvements)* Run bounded workflow trials with automatic rollback by @DamianReeves
- *(improvements)* Promote reviewed workflow changes and adopt selected runs by @DamianReeves
- *(improvements)* Review and promote workflow changes across clients by @DamianReeves
- *(setup)* Add skills and software factory setup with doctor --fix ([#229](https://github.com/moonrockz/mission-control/pull/229)) by @DamianReeves
- *(server)* Adopt moon-lander-actors@0.23.0 and idempotent worker retries ([#227](https://github.com/moonrockz/mission-control/pull/227)) by @DamianReeves
- *(people)* Add a shared directory and scoped leadership roles ([#228](https://github.com/moonrockz/mission-control/pull/228)) by @DamianReeves
- *(ci)* Observe CI failures, retry costs, and per-job failure counts by @DamianReeves
- *(ledger)* Trace discoveries, revisions, and verified ready handoffs ([#234](https://github.com/moonrockz/mission-control/pull/234)) by @DamianReeves
- *(ledger)* Connect work, execution, and release outcomes (Group 2) ([#235](https://github.com/moonrockz/mission-control/pull/235)) by @DamianReeves
- *(ledger)* Add opt-in Git journal publication and reconciliation (Group 3) ([#237](https://github.com/moonrockz/mission-control/pull/237)) by @DamianReeves
- *(ledger)* Build local workflow history reports and SQLite index ([#238](https://github.com/moonrockz/mission-control/pull/238)) by @DamianReeves
- *(ledger)* Add retention previews, verified archiving, local compaction, and restoration (Group 5) ([#239](https://github.com/moonrockz/mission-control/pull/239)) by @DamianReeves

### 🐛 Bug fixes

- *(intent)* Persist unambiguous worktree keys and escape adopted YAML titles by @DamianReeves
- *(intent,runs)* Enforce cross-platform path safety and relative commit timestamps by @DamianReeves
- *(web)* Normalize Windows JS exponents before bun bundling by @DamianReeves
- *(ci)* Default zig native tests to 1 job to prevent Linux runner OOM by @DamianReeves
- *(cli)* Initialize the isolated provider environment on Windows by @DamianReeves
- *(web)* End reconnect attempts when the browser discards a page ([#202](https://github.com/moonrockz/mission-control/pull/202)) by @DamianReeves
- *(triggers)* Preserve active subscriptions and bound provider waits by @DamianReeves
- *(triggers)* Keep Windows builds within compiler limits by @DamianReeves
- *(server)* Release the instance lock before closing its file by @DamianReeves
- *(ci)* Await the trigger journal and serialize native builds on Actions by @DamianReeves
- *(knowledge)* Suggest a usable Markdown list entry for unindexed pages by @DamianReeves
- *(products)* Index new products in preview and save by @DamianReeves
- *(server)* Keep setup index text out of Studio preview replies by @DamianReeves
- *(improvements)* Preserve trial origins and advance approved plans by @DamianReeves
- *(improvements)* Isolate stale decisions during recovery by @DamianReeves
- *(improvements)* Align command registration and help with the contract by @DamianReeves
- *(web)* Abort session checks synchronously before reload by @DamianReeves
- *(trials)* Exclude check results at or after the baseline cutoff by @DamianReeves

### ⚡ Performance

- *(server)* Promote list_products to interactive priority and cache source and product loads ([#187](https://github.com/moonrockz/mission-control/pull/187)) by @DamianReeves
- *(validation)* Speed up RDF datasets, OpenSpec checks, and validate concurrency ([#214](https://github.com/moonrockz/mission-control/pull/214)) by @DamianReeves
- *(ci)* Reuse native release CLI and build launch stubs in debug mode ([#223](https://github.com/moonrockz/mission-control/pull/223)) by @DamianReeves
- *(ci)* Split native release builds from test stubs and use clang on Linux ([#230](https://github.com/moonrockz/mission-control/pull/230)) by @DamianReeves

### 🚜 Refactoring

- *(okf)* [**breaking**] Separate the format library from Mission Control knowledge ([#212](https://github.com/moonrockz/mission-control/pull/212)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Define HTML design review for campaign #184 ([#186](https://github.com/moonrockz/mission-control/pull/186)) by @DamianReeves
- *(openspec)* Add Project 3 (#117) requirements wave (4 changes) by @DamianReeves
- *(openspec)* Archive Project 3 (#117) changes by @DamianReeves
- *(triggers)* Define workflow automation and owner controls by @DamianReeves
- *(triggers)* Preserve workspace Sessions when archiving Automation by @DamianReeves
- *(triggers)* Archive the workflow automation campaign by @DamianReeves
- *(openspec)* Sync and archive account and guided onboarding ([#211](https://github.com/moonrockz/mission-control/pull/211)) by @DamianReeves
- *(improvements)* Specify the workflow improvement loop by @DamianReeves
- *(openspec)* Archive add-performance-auditor-and-reviewer ([#218](https://github.com/moonrockz/mission-control/pull/218)) by @DamianReeves
- *(openspec)* Define the Moonbase setup fixes by @DamianReeves
- *(cli)* Explain guided setup and opening an existing checkout on 0.16.0 by @DamianReeves
- *(openspec)* Archive the three Moonbase setup changes by @DamianReeves
- *(openspec)* Archive setup-repo-factory-and-doctor-fix ([#231](https://github.com/moonrockz/mission-control/pull/231)) by @DamianReeves
- *(openspec)* Add requirements wave for CI reliability campaign by @DamianReeves
- *(openspec)* Archive completed CI reliability campaign changes by @DamianReeves
- *(openspec)* Archive the five workflow improvement changes by @DamianReeves
- *(openspec)* Define GitHub identity linking for personal accounts by @DamianReeves
- *(dictionary)* Distinguish instance accounts from principals by @DamianReeves
- *(openspec)* Archive add-workflow-ledger and sync workflow ledger specs ([#240](https://github.com/moonrockz/mission-control/pull/240)) by @DamianReeves

### 🧪 Testing

- *(launch)* Isolate scenario plans between concurrent feature groups by @DamianReeves
- *(server)* Hold a readable project list during registration cancellation by @DamianReeves
- *(products)* Escape the Windows mount path in the Assist fixture by @DamianReeves
- *(server)* Isolate form assistance scenarios and synchronize cancellation by @DamianReeves
- *(server)* Await committed form turns without polling the writer by @DamianReeves
- *(server)* Isolate independent form previews from the warm cache regression by @DamianReeves
- *(cli)* Verify the improvement workflow in pack listings by @DamianReeves
- *(improvements)* Isolate evidence replay from poll deadlines by @DamianReeves

### 🏗️ Build and CI

- Allow time for sequential native release builds by @DamianReeves
- Scope browser checks and require all engines for releases ([#225](https://github.com/moonrockz/mission-control/pull/225)) by @DamianReeves
- *(rego)* Cache Java SDK JARs and add bounded download retries by @DamianReeves
- *(local)* Register Rego JAR cache step in ci-local coverage table by @DamianReeves

### ⚙️ Maintenance

- Merge main into the triggers campaign by @DamianReeves
- *(hooks)* Run lint and validate in pre-push instead of full test suite ([#192](https://github.com/moonrockz/mission-control/pull/192)) by @DamianReeves
- Merge main into the triggers campaign by @DamianReeves
- Merge workspace Sessions into the triggers campaign by @DamianReeves
- Merge tracked workspaces and shared bundles into the triggers campaign by @DamianReeves
- Merge hosted agent sessions into the triggers campaign by @DamianReeves
- Merge connected work and reviews into the triggers campaign by @DamianReeves
- Merge Products Studio Assist into the triggers campaign by @DamianReeves
- Merge focused Home actions into the triggers campaign by @DamianReeves
- Merge browser reconnect cleanup into the triggers campaign by @DamianReeves
- Merge Studio Assist updates into the triggers campaign by @DamianReeves
- Merge decision replay into the triggers campaign by @DamianReeves
- *(triggers)* Integrate Home setup and Config DB from main by @DamianReeves
- *(tools)* Release tools-v0.6.0 ([#207](https://github.com/moonrockz/mission-control/pull/207)) by @DamianReeves
- *(triggers)* Align with main through the 0.17.0 release by @DamianReeves
- *(triggers)* Integrate first-use setup, Account and Product Studio by @DamianReeves
- *(triggers)* Integrate the guided onboarding archive by @DamianReeves
- *(improvements)* Integrate validation updates from main by @DamianReeves
- *(improvements)* Integrate worker supervision and diagnostics from main by @DamianReeves
- *(openspec)* Archive separate-okf-core, adopt-lander-workers, and show-supervised-activity ([#217](https://github.com/moonrockz/mission-control/pull/217)) by @DamianReeves
- *(improvements)* Integrate archived requirements from main by @DamianReeves
- *(ci)* Merge main into the Moonbase setup campaign by @DamianReeves
- *(improvements)* Integrate setup fixes and browser verification from main by @DamianReeves
- *(improvements)* Integrate factory setup and worker retries from main by @DamianReeves
- *(improvements)* Integrate Linux build changes from main by @DamianReeves
- *(improvements)* Integrate the shared people directory from main by @DamianReeves
- *(improvements)* Integrate connection recovery and CI reliability from main by @DamianReeves
- *(improvements)* Integrate the workflow ledger from main by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.16.0...v0.18.0

## [0.16.0] - 2026-12-12

Mission Control 0.16.0 completes the Extensions campaign, brings full `kb` command support to Windows, adds in-place product authoring with Git archive and recycle-bin lifecycle management, and improves consumer workspace and agent ergonomics.

Teams can now write structure provider, classifier, and check extensions in TypeScript (`kits/typescript`) or Scala (`kits/scala`), run extension classifiers and checks inside `mission-control kb rules test` and server rule-test views under permit and load limits, and follow four runnable step-by-step tutorials under `docs/tutorials/` (verified continuously with `mise run test:tutorials`).

`mission-control kb` (`validate`, `rules`, `profiles`) and `moonrockz/okf` file-system stores now run on Windows with unified typed paths, per-drive stores, consistent dot-folder and unreadable-entry handling, native `\` text output, and cross-platform `/` JSONL records.

The **Products** view gains an in-place authoring studio with **Form | OKF Markdown** preview and canonical `kb` bundle bootstrapping, Git-committed **Archive** (`archived: true`), a local gitignored **Recycle bin** (`.mission-control/trash/`), full `mission-control product` CLI parity (`create`, `update`, `archive`, `restore`, `bin`, `trash`, `purge`), and the Cobalt color theme.

Consumer workspaces benefit from uniform CLI command-group help, automatic OpenSpec discovery without noisy OKF findings on non-OKF repositories, direct navigation from web **Problems** entries to source files, configuration, rules, and products, fixes to Author Rego Rule targeting, Rules header wrapping, and external link clicks, and OS user env-var passthrough for agent CLI auth plus a Retry action for failed turns.

This release includes breaking changes to the `delivery.run`, `delivery.parked_run`, and `product` JSONL records (now on compatibility line `0.2`, `"v":"0.2.0"`, with wrapper union encoding; `0.1.x` lines are refused with exit 2) and to `ProductRecord` construction in `moonrockz/mission-control-cli/output`. Reload open web UI pages after upgrading the server.

For this repository's software factory and CI, the release adds scarce-runner consolidation gated by `ci:windows`, `ci:macos`, and `ci:binaries` labels, language-split factory skills (`tools-v0.4.0`), port parity commands (`tools-v0.5.0`), the spike flow, and batched Git reads in `list_runs`.

### ⚠️ Breaking changes

- *(cli)* `moonrockz/mission-control-cli/output`: `ProductRecord` fields are now private and values must be constructed via `ProductRecord::ProductRecord`, `ProductRecord::declared`, or `ProductRecord::standalone_component`, rejecting standalone `Component` records with a parent suite, member products, or nested components.
- *(extensions)* `delivery.run`, `delivery.parked_run`, and `product` JSONL records now use compatibility line `0.2` (`v 0.2.0`) with wrapper union encoding; `0.1.x` lines of these three record types are refused with `UnsupportedVersion` (exit 2). ([#173](https://github.com/moonrockz/mission-control/pull/173))

### 🚀 Features

- *(factory)* Split shared skills by language profile and release tools 0.4.0 (Wave B) ([#169](https://github.com/moonrockz/mission-control/pull/169)) by @DamianReeves
- *(tools)* Add port manifest and port parity commands and release tools 0.5.0 (Wave C) ([#170](https://github.com/moonrockz/mission-control/pull/170)) by @DamianReeves
- *(products)* Add product authoring studio, Git archive, recycle bin, CLI parity, and Cobalt theme ([#171](https://github.com/moonrockz/mission-control/pull/171)) by @DamianReeves
- *(extensions)* [**breaking**] Run extensions in rule tests, support kb on Windows, add tutorials, and move delivery/product JSONL records to 0.2 ([#173](https://github.com/moonrockz/mission-control/pull/173)) by @DamianReeves
- Improve consumer workspace ergonomics across CLI, OKF, and web Problems (#148) ([#177](https://github.com/moonrockz/mission-control/pull/177)) by @DamianReeves

### 🐛 Bug fixes

- *(release)* Wait up to 10 minutes for prebuilt wasm in verify-cli by @DamianReeves
- *(tools)* Resolve git and openspec from absolute PATH entries on Windows by @DamianReeves
- *(server)* Omit absolute host paths from unusable extension and policy file reasons by @DamianReeves
- *(hardening)* Address adversarial and code review findings by @DamianReeves
- *(products)* Clear inline charter on Clear and preserve cross-bundle requirement links ([#174](https://github.com/moonrockz/mission-control/pull/174)) by @DamianReeves
- *(web)* Fix Author Rego Rule targeting, Rules header wrapping, and external link clicks (#172) ([#181](https://github.com/moonrockz/mission-control/pull/181)) by @DamianReeves
- *(agents)* Pass OS user env vars for CLI auth and add Retry for failed turns (#182) ([#183](https://github.com/moonrockz/mission-control/pull/183)) by @DamianReeves

### ⚡ Performance

- *(server)* Batch git reads in list_runs to reduce process spawns ([#168](https://github.com/moonrockz/mission-control/pull/168)) by @DamianReeves

### 🚜 Refactoring

- *(cli)* [**breaking**] Enforce standalone component invariants in ProductRecord by @DamianReeves

### 📚 Documentation

- *(openspec)* Record cross-platform evidence and archive add-local-ci-proxy ([#164](https://github.com/moonrockz/mission-control/pull/164)) by @DamianReeves
- *(openspec)* Archive consolidate-scarce-ci-runners ([#165](https://github.com/moonrockz/mission-control/pull/165)) by @DamianReeves
- *(factory)* Define the spike flow in SOFTWARE_FACTORY.md ([#167](https://github.com/moonrockz/mission-control/pull/167)) by @DamianReeves

### 🏗️ Build and CI

- Consolidate scarce runners and gate non-Linux slices behind labels ([#161](https://github.com/moonrockz/mission-control/pull/161)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.15.0...v0.16.0

## [0.15.0] - 2026-12-11

Mission Control 0.15.0 brings delivery visibility across workflows, workspace diagnostics, and domain language.

Workspaces can now declare layered workflow contracts under `.mission-control/workflows/` and configure them in the `workflow` section of `mission-control.toml`. The server resolves and merges workflow packs fail-closed when a committed configuration cannot be read, and the Plan view shows the effective workflow contract alongside live stage evaluations. The guide is `docs/guides/workflow-packs.md`.

The bottom drawer now includes a **Problems** tab backed by a new `list_workspace_problems` server command. It collects validation findings, rule-plan issues, workflow and configuration problems, and prose term audit findings in one place, sorted with errors first, with severity toggles, command-palette actions, and `F8` / `Shift+F8` navigation to each problem's document or view.

Domain terminology now lives in the project data dictionary under `.mission-control/dictionary/` instead of `CONTEXT.md`. The new `mission-control dictionary` command group (`show`, `add`, `alias`, `deprecate`, `format`, and `audit`) manages local Turtle files in canonical deterministic form and audits workspace prose against non-preferred and deprecated terms (`docs/guides/domain-terms.md`).

Mission Control's own model, contracts, OKF native format, and web UI now use framework-neutral requirements language: a "requirements specification" with a `current` or `proposed` baseline and a `requirement-change` fact, while keeping OpenSpec terms inside the OpenSpec profile and adapter.

This release contains breaking changes across `moonrockz/intent`, `moonrockz/mission-control-contracts`, `moonrockz/okf`, `moonrockz/rdf`, `moonrockz/mission-control-server`, and `moonrockz/mission-control-web` (listed below). Reload open web UI pages after upgrading the server.

For this repository's software factory, the release adds the local CI proxy (`mise run ci:local`, including a Linux container matching GitHub Linux runners), the CI-optimized campaign flow, SDD framework fixtures, and `mission-control-tools` 0.3.0 (`factory converge`, managed bundles, and the consumer skill).

### ⚠️ Breaking changes

- *(intent)* `moonrockz/intent` has one role `RequirementsSpecification` with a `baseline`, and a requirement with an optional `change`. `moonrockz/mission-control-contracts` sends the role as `{"RequirementsSpecification":"Proposed"}` and the member `change`; the old role names and the member `kind` are refused. `moonrockz/okf` uses the type `Requirements Specification` with `baseline: current` or `proposed` in native frontmatter; export refuses the earlier types `Specification` and `Spec Delta` and names the migration.
- *(dictionary)* `moonrockz/rdf`: `serialize_turtle` writes subjects, predicates, and objects in character order with `rdf:type` first, writes prefix declarations in the order of its prefix list, writes `xsd:boolean` literals (`true`/`false`) as bare words, and writes `xsd:string` literals as plain literals; `BlankNodeId` refuses labels starting with a hyphen; `parse_turtle` and `VocabularyTerm::VocabularyTerm` gained optional labelled arguments. `moonrockz/mission-control-server`: `audit_intent_prose` gained the optional labelled argument `replaced_by`. `CONTEXT.md` is removed in favor of `.mission-control/dictionary/`.
- *(workflows)* `moonrockz/mission-control-contracts`: replies of `evaluate_workspace_sdlc` and `save_workspace_workflow` require `effective_workflow` and `contract` (reload open web UI pages after upgrading the server); `next_stage` follows the first transition from the current stage in the effective workflow.
- *(problems)* `moonrockz/mission-control-server`: `MountConfigResult` replaces separate `problems` with paired `LayeredSourceProblem` entries (with a `source_problems()` helper), `WorkerOp` gains `ListWorkspaceProblems`, and `WorkspaceScorecards` gains `problems`.

### 🚀 Features

- *(factory)* Add the local CI proxy by @DamianReeves
- *(intent)* [**breaking**] Use framework-neutral requirements language by @DamianReeves
- *(dictionary)* [**breaking**] Add the project data dictionary and domain language tooling by @DamianReeves
- *(workflows)* [**breaking**] Add workflow contracts, layered packs, and Plan UI contract panel by @DamianReeves
- *(problems)* [**breaking**] Add the workspace Problems panel, RPC, and keyboard navigation by @DamianReeves
- *(tools)* Add factory converge, managed bundles, and consumer skill (tools 0.3.0) ([#160](https://github.com/moonrockz/mission-control/pull/160)) by @DamianReeves

### 🐛 Bug fixes

- *(factory)* Retry the tool install of the CI container after a reshim by @DamianReeves
- *(factory)* Give uv a global version in the CI container by @DamianReeves
- *(factory)* Match the local CI container to a GitHub Linux runner by @DamianReeves
- *(tests)* Use MountConfigResult::source_problems in workspace-acceptance by @DamianReeves
- *(dictionary)* Deduplicate format targets before planning writes by @DamianReeves
- *(web)* Compare filtered palette results on Enter by @DamianReeves

### 📚 Documentation

- *(openspec)* Add the CI-optimized campaign flow change by @DamianReeves
- *(factory)* Add the CI-optimized campaign flow by @DamianReeves
- *(guides)* Address user-docs review findings across guides by @DamianReeves
- *(openspec)* Tick tasks and archive all 7 delivery-visibility campaign changes by @DamianReeves
- *(openspec)* Keep incomplete add-local-ci-proxy active and close domain-language task 1.1 by @DamianReeves

### 🧪 Testing

- *(intent)* Add SDD framework fixtures and scope the OpenSpec profile by @DamianReeves
- Fix Windows faults of the link, removal and mount tests by @DamianReeves
- *(tools)* Guard Windows file symlink privilege and path separator in bundle tests by @DamianReeves
- *(server)* Align with_limited_folder timeout with with_case 60s limit by @DamianReeves

### 🏗️ Build and CI

- *(release-tools)* Run the smoke check on each platform ([#155](https://github.com/moonrockz/mission-control/pull/155)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.14.0...v0.15.0

## [0.14.0] - 2026-12-10

Mission Control 0.14.0 changes how you move through the app. A strip of seven items on the left replaces the four tabs, with the keys 1 to 7. Home is now the first page: it shows the work in flight on each branch and change, with its health against the plan, the open pull requests, the merges of the last day and a folder of parked branches. The command `mission-control run list` prints the same runs.

The new Products view shows the products, suites and components of a workspace as two graphs: the landscape and the interactions of the components. The opt-in OKF profile `product` reads and validates these documents, and `mission-control product list` prints them. Settings has a new Data Dictionary page, and the dictionary can show or hide the read-only `mc:` vocabulary.

Extensions can now also be a classifier or a check of a rule pack. A classifier gives facts about the parts of a document, and a check gives findings with their own points. Teams can write an extension in TypeScript or in Scala with the guest kits in `kits/`. The guide is `docs/guides/extensions.md`.

This release has a breaking change. Each discriminated union of the contracts now has one JSON form: an object with the constructor name as its one key, or the constructor name as a text for a variant without a payload. Readers refuse the old forms. The CLI JSONL records `project` and `workspace` are now version 0.2.0, `workspace.source` and `workspace.source.problem` are 0.3.0, and `server.json` is format 2. A client of an older version must change with the server.

The server now runs the expensive analysis of a workspace (scan, parse, validation, views and scores) in supervised child worker processes, so the server answers other requests while it works. It keeps the results in a cache and updates a bundle only for the documents that changed.

For this repository's software factory, the release adds the `user-docs` skill and the `docs-writer` agent, with a 100-point scoring rubric, a doc review mode and screenshots of the web UI in the guides.

### ⚠️ Breaking changes

- *(extensions)* JSON wire representations of discriminated unions, unit-only enums, suberrors, CLI JSONL records (project/workspace 0.2.0, workspace.source/workspace.source.problem 0.3.0), and server.json now use exact MoonBit constructor wrapper objects and strings and refuse legacy discriminator or derived-array forms. ([#135](https://github.com/moonrockz/mission-control/pull/135))

### 🚀 Features

- *(server)* Run workspace analysis in supervised child workers ([#133](https://github.com/moonrockz/mission-control/pull/133)) by @DamianReeves
- Add the shell strip and Home on the work of today ([#132](https://github.com/moonrockz/mission-control/pull/132)) by @DamianReeves
- *(extensions)* [**breaking**] Add classifier and check extensions and guest kits, and encode unions in the wrapper form ([#135](https://github.com/moonrockz/mission-control/pull/135)) by @DamianReeves
- *(products)* Add product vocabulary, ProductProfile, CLI list, and Products view ([#138](https://github.com/moonrockz/mission-control/pull/138)) by @DamianReeves
- *(factory)* Add user-docs skill, scoring rubric, UI screenshots, and doc review triggers ([#139](https://github.com/moonrockz/mission-control/pull/139)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive the server analysis workers change ([#136](https://github.com/moonrockz/mission-control/pull/136)) by @DamianReeves
- *(openspec)* Archive the shell strip and Home change ([#137](https://github.com/moonrockz/mission-control/pull/137)) by @DamianReeves
- *(openspec)* Archive product vocabulary and Products view change ([#140](https://github.com/moonrockz/mission-control/pull/140)) by @DamianReeves

### 🧪 Testing

- *(server)* Make the pipes of the start commands before the first command starts ([#131](https://github.com/moonrockz/mission-control/pull/131)) by @DamianReeves

### ⚙️ Maintenance

- *(tools)* Release mission-control-tools 0.2.0 ([#151](https://github.com/moonrockz/mission-control/pull/151)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.13.0...v0.14.0

## [0.13.0] - 2026-12-09

Mission Control 0.13.0 restores the load time of a large workspace. Since the fact-driven scoring of 0.11.0 ([#98](https://github.com/moonrockz/mission-control/pull/98)), the server did the same work again for each rule and each position in a document, and it answered no other request while it built the views of a workspace. On a workspace of 573 documents on Windows, 0.12.0 needed about 81 seconds to load the five workspace sections together, and the browser lost its connection before the last one arrived. 0.13.0 loads them in about 10 seconds, and the server answers a small request in about 2 seconds during that time. Scores, classifications, findings and freshness are the same as in 0.12.0.

One request at a time now builds resource views, and the build gives other requests a turn after each document. The load of the rule plans and the steps after the build still run without a turn, so a workspace with very large documents can still hold the server for a while.

The release also has the first wave of extensions. A WebAssembly module can now give Mission Control the outline of a file format that it does not know. A project declares the module under `kb.extensions.<name>` with a `structure` key, and the server command `read_resource_view` gives the parts of a file of that format, so a classifier rule gives its facts to these parts as for a Markdown file. A module gets no file, no network, no clock and no random source, and a call has limits for memory, instructions and time. A project loads its own module only with the permit `extensions.project = "allow"`. The host is the new module `moonrockz/resource-extism`, and the six native binaries have its engine. This wave has limits: rules and scores read only Markdown documents, no screen of the app opens a file of a declared format, and the wasm form of the command and the desktop shell have no extension host. The guide is `docs/guides/extensions.md`.

For this repository's software factory, the release adds the delivery manager: an agent and a skill that run the `delivery-convergence` draft check at each delivery checkpoint and give one verdict (continue, cut the scope, or ask the owner one question).

### 🚀 Features

- *(factory)* Add the delivery manager ([#110](https://github.com/moonrockz/mission-control/pull/110)) by @DamianReeves
- *(extensions)* Run WebAssembly extensions and use them as structure providers ([#123](https://github.com/moonrockz/mission-control/pull/123)) by @DamianReeves

### 🐛 Bug fixes

- *(server)* Restore the load time of a large workspace ([#112](https://github.com/moonrockz/mission-control/pull/112)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Propose the extensions campaign ([#108](https://github.com/moonrockz/mission-control/pull/108)) by @DamianReeves
- *(openspec)* Archive the delivery manager change ([#111](https://github.com/moonrockz/mission-control/pull/111)) by @DamianReeves
- *(openspec)* Archive the situation ledger change ([#124](https://github.com/moonrockz/mission-control/pull/124)) by @DamianReeves

### 🏗️ Build and CI

- Provide unzip on the new Windows runner image ([#122](https://github.com/moonrockz/mission-control/pull/122)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.12.0...v0.13.0

## [0.12.0] - 2026-12-09

Mission Control 0.12.0 introduces **AI Agent Enlistment** across the core runtime, CLI, server, and web UI, alongside the opt-in **Factory Situation and Verification Ledger**.

You can now enlist local Claude Code and Codex CLI agents directly from Mission Control (`mission-control agent ...`, `mission-control doctor`, or the new **Agent Sessions** drawer and contextual **Enlist agent** buttons across Review, Scoring findings, Knowledge Base, Data Dictionary, and Rules). The new `moonrockz/mission-control-agents` module provides the pure four-target session/turn domain model, event-sourced `JsonlStore` persistence, pure Claude/Codex streaming JSONL dialects, fail-closed mutation ceilings (`read-only` by default), and cross-platform process-tree supervision. Guided authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, and `ResolveFindings`) verify proposals against the live workspace OKF/EARS/RDF/Rego evaluators before applying single-file diffs atomically under workspace lockfiles, with typed `StaleConflict` rebase recovery and automatic workspace cache refresh. In the web UI, the **Agent Sessions** drawer streams live session updates with watermark reconciliation and idempotent `client_request_id` reconnect recovery, adapting into a modal dialog sheet on narrow viewports. This release also adds the pure `pkgs/factory` event-sourced situation and verification ledger and `mission-control-tools factory` CLI commands for tracking review findings, evidence freshness, and escalation loops.

### 🚀 Features

- *(factory)* Add event-sourced situation and verification ledger ([#102](https://github.com/moonrockz/mission-control/pull/102)) by @DamianReeves
- *(agents)* Integrate AI agent runtime core and CLI providers (Wave A) ([#103](https://github.com/moonrockz/mission-control/pull/103)) by @DamianReeves
- *(agents)* Integrate Wave B authoring actions and web UI (moonbase-wfh) ([#104](https://github.com/moonrockz/mission-control/pull/104)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Propose AI agent enlistment campaign ([#101](https://github.com/moonrockz/mission-control/pull/101)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.11.0...v0.12.0

## [0.11.0] - 2026-12-08

Mission Control 0.11.0 computes document, change, and workspace scores from one shared resource read model and fact-driven rule engine, adds a Knowledge **Rules** view to inspect active rule plans and merge layer decisions, introduces document reading time and browser voice narration, and publishes the pure `moonrockz/numerics` module for exact decimal arithmetic.

In Review and the Knowledge Base, documents now show estimated reading times (200 wpm prose, 100 wpm code, 15s per diagram, omitting frontmatter) with optional per-section badges and section-aware browser speech synthesis (**Listen**, playback controls, voice curation in Settings, and safe fallback when speech synthesis is unavailable). Structured mode is now driven directly by `read_resource_view` using Markdown structure providers and layered YAML/Rego classifiers with fact-origin trust (`TRUST-1`). Rule packs accept exact decimal `weight` values, `openspec-quality` and dictionary rules replace ad-hoc `DocumentScorer` classes, an `Error Findings` gate fails on error findings by default, and a new **Scoring** inspector tab displays grades, scored parts, findings, jump-to-source links, and the active rubric. Standalone `.rego` policies and YAML rule packs support Rego classifiers (`custom.okf.classifier` / `rego`), unifying OpenSpec parsing on `ResourceView` projections. A new **Knowledge → Rules** view (`read_rule_plan`) shows workspace policies, layer steps, refused replacements, live findings, and gates in both desktop and narrow layouts. Software factory automation also gains `mise run factory:metrics` and baseline executable checks (`validate:factory`).

### ⚠️ Breaking changes

- *(numerics,resource,okf,web,factory)* `DecimalError` constructors matched through `moonrockz/rego/value` must now be qualified as `@value.DecimalError::<Constructor>`. `Decimal::round` and `Decimal::trunc` take an optional `places` argument (`d => d.round()` / `d => d.trunc()`), `Decimal::add`, `sub`, `mul`, `to_bigint`, and `from_bigint` raise `DecimalError`, and Rego policies exceeding 10,000,000 digits fail with `EvalError::DecimalLimit` in both default and strict modes. ([#97](https://github.com/moonrockz/mission-control/pull/97))
- *(okf,server,web)* `evaluate_workspace_sdlc` and `save_workspace_workflow` now return decimal `WireScoreOutcome` values (`{"Scored":{"score":"97.17","grade":"A"}}` or `"Unscored"`) instead of integer scores, `read_scorecard` is new, and `DocumentScorer` and its helpers are removed from `moonrockz/mission-control-server`; **reload each open web UI page after upgrading a server**. Rule packs accept the `weight` key; **remove every `weight` key from rule packs before rolling back to an older release**. `kb validate` no longer reports requirement headings inside list items or block quotes, filters bundle pack vocabulary for root rules without `trust-lower-facts`, applies bundle-layer product profiles to that bundle's documents, and refuses non-regular or oversized policy files (> 2 MiB; packs/policies > 256 KiB), sources past the 256th plan source, and project-file sources outside the workspace root before reading. In `moonrockz/okf/openspec`, `parse_spec` and `parse_tasks` are removed from the public API, `custom.okf.classifier` is reserved in standalone `.rego` metadata, and `rego-classifier-failed` is a reserved merge-rule name. ([#98](https://github.com/moonrockz/mission-control/pull/98))

### 🚀 Features

- *(web)* Add document reading time and browser voice narration ([#95](https://github.com/moonrockz/mission-control/pull/95)) by @DamianReeves
- *(factory)* Add executable check baseline and evidence-based reviews ([#96](https://github.com/moonrockz/mission-control/pull/96)) by @DamianReeves
- *(numerics,resource,okf,web,factory)* [**breaking**] Add shared decimals, resource read model, and factory metrics ([#97](https://github.com/moonrockz/mission-control/pull/97)) by @DamianReeves
- *(okf,server,web)* [**breaking**] Score resources from facts and add Rego classifier tier (Wave B) ([#98](https://github.com/moonrockz/mission-control/pull/98)) by @DamianReeves
- *(okf,contracts,server,web)* Add Rules view and merge layer steps ([#99](https://github.com/moonrockz/mission-control/pull/99)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Requirements for the document scoring campaign ([#94](https://github.com/moonrockz/mission-control/pull/94)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.10.0...v0.11.0

## [0.10.0] - 2026-12-07

Notes are now comments, in every layer: the commands, the log `.mission-control/comments.jsonl`, the identifiers and the web UI. This is a breaking change for each client of the commands. A workspace that still has a 0.9.0 `notes.jsonl` shows a **Convert** control in the new Comments tab. The server refuses each comment write until the log is converted. The Comments tab is a separate inspector tab in Review and in the Knowledge Base. You can write a comment where you read: below the selected lines in Source mode, or on a section card in Structured mode. Highlights and margin pins in Structured and Preview mode open the thread. The Knowledge Base reader has a Structured mode, which is the default. When the server refuses a comment write, the reason now shows next to the control that sent the write.

### ⚠️ Breaking changes

- The commands list_workspace_notes and add_note are now list_workspace_comments and add_comment, the reply WorkspaceNotes is WorkspaceComments, and the Reply target field note is comment. The log is .mission-control/comments.jsonl with CommentAdded events, a comment field and urn:mc:comment: identifiers. ([#83](https://github.com/moonrockz/mission-control/pull/83))

### 🚀 Features

- [**breaking**] Rename notes to comments, with a Comments tab, inline composers and marks in every mode ([#83](https://github.com/moonrockz/mission-control/pull/83)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive rename-notes-to-comments and sync main specs ([#84](https://github.com/moonrockz/mission-control/pull/84)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.9.0...v0.10.0

## [0.9.0] - 2026-12-07

Reviewers can now add notes to a document or to a range of its text, reply to them, and resolve or reopen each thread. The notes are W3C Web Annotations in `.mission-control/notes.jsonl`, and `.mission-control/resources.jsonl` records where each document is, so the notes go into Git with the branch and stay on a document after it moves, for example when OpenSpec archives a change. The web UI shows them in a Notes section of the Knowledge Base and Review panels, on a Review Notes surface, and as marks in a new Source view. The new `moonrockz/resource` module has the formats, the readers and the rules for moved documents.

### 🚀 Features

- *(web)* Add 4-slot workbench dock, main-canvas config editor, palette prefixes, live KB, and Plan Intents catalog ([#76](https://github.com/moonrockz/mission-control/pull/76)) by @DamianReeves
- Add notes on workspace documents and text ranges ([#81](https://github.com/moonrockz/mission-control/pull/81)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.8.0...v0.9.0

## [0.8.0] - 2026-12-06

Mission Control 0.8.0 finds the knowledge bundles of a workspace and reads the
RDF data dictionaries in them. Bundle discovery has declared, legacy and OKF
scan strategies, configured in `mission-control.toml`, and the web UI and the
`workspace.source` 0.2 records show the kind of each bundle and the strategies
that found it. `moonrockz/rdf` now reads Turtle, TriG, N-Triples, N-Quads,
RDF/XML and JSON-LD 1.1, passes the W3C RDF 1.1 and JSON-LD toRdf conformance
suites, and limits entity expansion, remote contexts, nesting and context work.
The Data Dictionary loads the FIBO production release (3,026 classes and
properties) with no problems. The web UI shows live workspace data, with
worktree dialogs, a Change and Gate Inspector, a diagnostics monitor, zoomable
diagrams and word wrap, and an 8-digit access code reconnects a browser to its
server. This release also fixes failures that showed only on Windows, and the
OKF browser store now reports a `createWritable()` write that the browser did
not keep. It has breaking changes in `moonrockz/rdf`, the dictionary wire
format (`WireDictionaryConcept` has a required `kind`) and
`Machine::read_file`, which now takes a read limit.

### ⚠️ Breaking changes

- *(dictionary)* JsonLdParseError now has the cases InvalidJson(line, detail), RemoteContext(url) and Processing(code, line). The cases InvalidStructure and InvalidTerm are removed. ([#74](https://github.com/moonrockz/mission-control/pull/74))

### 🚀 Features

- *(server)* Add single-use 8-digit access codes and POST /session/redeem endpoint by @DamianReeves
- *(cli)* Add mission-control token command with clipboard copy by @DamianReeves
- *(web)* Add clickable status reconnect trigger and floating 8-digit access code dialog by @DamianReeves
- *(server)* Add 8-digit access code recovery form to no-session page by @DamianReeves
- *(web)* Redesign Review reading packet sidebar for multi-change navigation and document context by @DamianReeves
- *(web)* Add persistent word-wrap toggle for code viewers and editors by @DamianReeves
- *(web)* Render spec Purpose sections and fenced diagrams via moonrockz/diagrams by @DamianReeves
- *(web)* Add Fit framing and per-diagram zoom slider controls by @DamianReeves
- *(web)* Step diagram zoom from actual Fit size and add lightbox overlay, fullscreen, and new-tab viewer by @DamianReeves
- *(web)* Add mouse drag-pan and keyboard spatial navigation for zoomed diagrams by @DamianReeves
- *(web)* Diversify flowchart and state diagram node colors across archify palette families by @DamianReeves
- Live workspace lifecycle UI, change navigation, and diagnostics monitor ([#72](https://github.com/moonrockz/mission-control/pull/72)) by @DamianReeves
- *(dictionary)* [**breaking**] Discover knowledge bundles and read RDF data dictionaries ([#74](https://github.com/moonrockz/mission-control/pull/74)) by @DamianReeves

### 🐛 Bug fixes

- *(web)* Drive sidebar cards and project strip from live workspace telemetry by @DamianReeves
- *(web)* Render live specs and empty states instead of mockup fallback in Plan, Build, and Review by @DamianReeves
- *(web)* Render live Data Dictionary and Knowledge Base views without mockup fallback by @DamianReeves
- *(web)* Drive State Machine and BPMN 2.0 diagrams from live workspace intent and workflow by @DamianReeves
- *(server)* Resolve meaningful OpenSpec titles and canonical reading packet order by @DamianReeves
- *(web)* Render structured Markdown section cards and formatted Preview instead of raw source by @DamianReeves
- Harden loopback URL parsing, diagram tab CSP isolation, domain types, and QuickCheck laws by @DamianReeves
- Distinguish main-spec review target, clear diagram overlay on disconnect, and add access-code OpenSpec change by @DamianReeves
- *(web)* Use full Unicode case folding in search and document 7-layer DAG by @DamianReeves

### 🚜 Refactoring

- *(web)* Modularize web UI into layered packages and embed static SVG/CSS assets by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive access-code-reconnect and ui-diagrams-and-word-wrap specs by @DamianReeves
- *(openspec)* Add modularize-web-ui change proposal, design, specs, and tasks by @DamianReeves
- *(web)* Add web agent instructions and ui-design skill across tools by @DamianReeves
- *(openspec)* Archive modularize-web-ui and sync main specs by @DamianReeves
- *(openspec)* Sync specs and archive completed changes ([#73](https://github.com/moonrockz/mission-control/pull/73)) by @DamianReeves

### 🧪 Testing

- *(browser)* Verify live workspace telemetry, empty states, and zero mockup bleed by @DamianReeves
- *(browser)* Verify clickable Reconnecting flow and 8-digit access code reconnect by @DamianReeves
- *(web)* Add QuickCheck domain laws for pure web UI types by @DamianReeves
- *(web)* Verify diagram overlay clears on terminal disconnect by @DamianReeves

### ⚙️ Maintenance

- *(server)* Update generated interface for access codes by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.7.0...v0.8.0

## [0.7.0] - 2026-12-05

Mission Control 0.7.0 introduces the live workspace platform across the web UI,
server, CLI, and MoonBit libraries. Workspaces now have deterministic URN
identities, peer Git worktree discovery and lifecycle commands
(`mission-control workspace list|show|sources|create|rename|reset|delete`), and
layered read-only/read-write workspace mounts. The unified adaptive workspace
shell projects live OpenSpec changes into Plan, Build, and Review, manages a
multi-graph RDF/SKOS Data Dictionary with Prose Term Audit and persistent
Turtle authoring, and evaluates live document scorecards and Rego v1 transition
gates backed by `.mission-control/workflow.toml`. This release also adds
`mission-control doctor` diagnostics, OPA Wasm ABI 1.3 execution for
`moonrockz/rego`, Windows ARM64 binaries, and publishes `moonrockz/intent`,
`moonrockz/rdf`, and `moonrockz/rego` to mooncakes.io.

### 🚀 Features

- *(rego)* Run policies in OPA Wasm hosts ([#55](https://github.com/moonrockz/mission-control/pull/55)) by @DamianReeves
- *(web)* Add unified adaptive workspace shell with mockup preview ([#60](https://github.com/moonrockz/mission-control/pull/60)) by @DamianReeves
- *(openspec)* Publish the Moonrockz Markdown design schema ([#62](https://github.com/moonrockz/mission-control/pull/62)) by @DamianReeves
- *(workspace)* Add workspace model, URN identities, TOML persistence, and live switching ([#63](https://github.com/moonrockz/mission-control/pull/63)) by @DamianReeves
- *(workspace)* Live workspace platform with OpenSpec, RDF dictionary, Rego scorecards, worktree lifecycle, and CLI doctor ([#67](https://github.com/moonrockz/mission-control/pull/67)) by @DamianReeves

### 🐛 Bug fixes

- *(release)* Add the command for Windows on ARM ([#58](https://github.com/moonrockz/mission-control/pull/58)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive desktop-download ([#57](https://github.com/moonrockz/mission-control/pull/57)) by @DamianReeves
- *(openspec)* Archive rego-wasm-abi and ci-specs-only ([#61](https://github.com/moonrockz/mission-control/pull/61)) by @DamianReeves
- *(openspec)* Guide diagram use in designs ([#64](https://github.com/moonrockz/mission-control/pull/64)) by @DamianReeves
- *(openspec)* Archive parallel-binaries ([#66](https://github.com/moonrockz/mission-control/pull/66)) by @DamianReeves

### 🏗️ Build and CI

- Skip the tests for a change of only requirements ([#59](https://github.com/moonrockz/mission-control/pull/59)) by @DamianReeves
- Build each native binary in its own job ([#65](https://github.com/moonrockz/mission-control/pull/65)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.6.0...v0.7.0

## [0.6.0] - 2026-12-04

The desktop app has a download now. `mission-control desktop install` gets the app
for Windows x64, macOS on Apple silicon or Linux x64, checks it and puts it in the
menu of the system. `mission-control desktop update` replaces it with a newer
version, and downloads the browser engine only when it changed. The new
configuration sections `download` and `desktop` set a proxy, its login, your own
certificates, a mirror and a fixed version. `HTTPS_PROXY` and `NO_PROXY` work also.
Each installation writes a log, and `--verbose` shows it on the terminal.
`config show` works on Windows now. `moonrockz/mission-control-desktop` has two
public traits, `DesktopProvider` and `ReleaseSource`, for another way to install
the app or to get its files. See the guide
[Desktop window](https://github.com/moonrockz/mission-control/blob/main/docs/guides/desktop.md).

### ⚠️ Breaking changes

- `mission-control-linux-x64.tar.gz` needs glibc 2.31 or later, such as Ubuntu 20.04, Debian 11 or RHEL 9. A static command cannot make encrypted connections. For Alpine and older systems, use the new file `mission-control-linux-x64-musl.tar.gz`, which cannot download the desktop app. ([#54](https://github.com/moonrockz/mission-control/pull/54))
- `mission-control desktop install`, `desktop update` and `desktop upgrade` do not open folders with these names. Use `mission-control desktop ./install`. ([#53](https://github.com/moonrockz/mission-control/pull/53))
- `Command::Desktop` of mission-control-contracts has a `DesktopCommand`. In mission-control-desktop, `InstallPlace::parse`, `MenuEntry::of_env` and the `to_json` of both types are removed, and `InstallPlace::instance_file` gives an optional path. ([#53](https://github.com/moonrockz/mission-control/pull/53))

### 🚀 Features

- *(desktop)* Install and update the desktop app with the command ([#53](https://github.com/moonrockz/mission-control/pull/53)) by @DamianReeves
- *(desktop)* Download the desktop app with the command ([#54](https://github.com/moonrockz/mission-control/pull/54)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.5.0...v0.6.0

## [0.5.0] - 2026-12-04

This release makes Mission Control an app for your projects.
`mission-control web .` starts a small server on your computer, adds the current
folder as a project and opens the list in the browser. The page has a command
palette (Ctrl+K) and a primary sidebar that you can hide, and each open page shows
a change at once. `mission-control project` adds, lists, shows and removes projects
in a terminal, also as JSONL records. `mission-control status`, `stop` and `serve`
control the server, and instances keep separate copies of Mission Control apart.
`mission-control desktop` opens the same page in a window of its own. This window
needs the desktop app, which has no download yet: `mise run desktop:install` builds
it from the repository on Windows, macOS and Linux x64. The new library
`moonrockz/mission-control-server` has the server, and the functions that find,
start, call and stop it. The OKF file store now works on Windows. The modules are
built and tested with MoonBit 1.0.0-rc1.

### ⚠️ Breaking changes

- `Command` and `Noun` of mission-control-contracts have new cases. `Host`, `Request`, `Record` and `UsageError` of the CLI packages have new fields and cases. The counter demo of mission-control-web is removed, and `app()` has a new form. ([#46](https://github.com/moonrockz/mission-control/pull/46))
- *(desktop)* `moonrockz/mission-control-desktop` is a library now, and its executable, `document`, `version_command` and `version_reply` are removed. `Command` has the new case `Desktop`, and the requests, records and failures of the CLI packages have new cases. The `address` of the records and the result of `Port::address` are a `ServerAddress`, not a `String`. ([#48](https://github.com/moonrockz/mission-control/pull/48))

### 🚀 Features

- [**breaking**] Add the web UI, its background server and the project commands ([#46](https://github.com/moonrockz/mission-control/pull/46)) by @DamianReeves
- *(web)* Hide and show the primary sidebar ([#47](https://github.com/moonrockz/mission-control/pull/47)) by @DamianReeves
- *(desktop)* [**breaking**] Open Mission Control in a desktop window ([#48](https://github.com/moonrockz/mission-control/pull/48)) by @DamianReeves
- *(desktop)* Install the app on Linux with a shared engine ([#50](https://github.com/moonrockz/mission-control/pull/50)) by @DamianReeves

### 🐛 Bug fixes

- *(okf)* Make the file store work on Windows ([#45](https://github.com/moonrockz/mission-control/pull/45)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive web-and-desktop-launch ([#49](https://github.com/moonrockz/mission-control/pull/49)) by @DamianReeves
- Put the apps and tools first on the front page ([#51](https://github.com/moonrockz/mission-control/pull/51)) by @DamianReeves

### 🏗️ Build and CI

- Upgrade MoonBit to 1.0.0-rc1 ([#44](https://github.com/moonrockz/mission-control/pull/44)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.4.0...v0.5.0

## [0.4.0] - 2026-12-03

This release adds `moonrockz/rego`, a pure four-target (`wasm`, `wasm-gc`,
`js` and `native`) OPA Rego v1 policy engine, and wires Rego validation rules
into OKF rule packs (`moonrockz/okf/packs`) and `mission-control kb`.
`moonrockz/rego` provides a lossless green CST and `SyntaxCursor`, strict Rego
v1 parser, immutable AST with `# METADATA` annotations, exact decimal
arithmetic, Plan IR compiler, backtracking Plan VM with `StepBudget`
termination, pure Tier-1 and Tier-2 standard library built-ins with
deterministic `Clock` and `RandomSeed` injection, and a pure `run_tests`
runner passing all 1,917 active OPA `v1.23.0` compliance cases. Policy authors
can write custom OKF rules either as embedded `rego:` checks inside YAML rule
packs or as standalone `.rego` files annotated with `# METADATA`
(`custom.okf.*`), governed by the same stricter-only layer rules as YAML
packs. `kb validate --use`, `kb rules list`, `kb rules show`, `kb rules check`
and `kb rules test` now support `.rego` policy files and adjacent
`*_test.rego` suites.

### 🚀 Features

- *(rego)* Add pure OPA Rego v1 engine and OKF Rego validation ([#42](https://github.com/moonrockz/mission-control/pull/42)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.3.0...v0.4.0

## [0.3.0] - 2026-12-02

This release adds the first application commands to `mission-control`.
`mission-control kb validate` checks OKF bundles, a set of related documents
(`--select`, `--related`, `--stdin`) or one document, with the OKF conformance
and advisory rules, the OpenSpec profile and your own YAML rule packs
(`moonrockz/okf/packs`). The command reads its settings from configuration
files found with the moon-lander conventions (for example
`.config/mission-control/config.yaml`) and from the `x-mission-control` key of
each bundle's root `index.md`. Bundles and flags can only make the rules
stricter, unless the configuration marks a rule as overridable. `kb rules`
lists, shows, checks and tests rules and packs, `kb profiles` describes the
built-in profiles, and `config show` prints each setting with its origin. Every
command writes text or versioned JSONL records (`--format jsonl`), with a JSON
Schema for each record type. Commands are now a noun and a verb, and releases
no longer ship `mission-control-gc.wasm`. On Windows, `kb` and `config` stop
with a message until drive-letter paths are supported.

### ⚠️ Breaking changes

- Contracts Command is a noun and verb tree and name() is replaced by path() and path_text(); okf FindingSubject has a new PackSubject case; the CLI builds for native and wasm only and releases no longer include mission-control-gc.wasm. ([#40](https://github.com/moonrockz/mission-control/pull/40))

### 🚀 Features

- *(site)* Add Telescope documentation site and GitHub Pages workflows ([#39](https://github.com/moonrockz/mission-control/pull/39)) by @DamianReeves
- [**breaking**] Add kb validate with YAML rule packs, layered configuration and JSONL output ([#40](https://github.com/moonrockz/mission-control/pull/40)) by @DamianReeves

### 🏗️ Build and CI

- Harden mise setup, scope yamllint to lint, and update OKF v0.3 docs ([#38](https://github.com/moonrockz/mission-control/pull/38)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.2.0...v0.3.0

## [0.2.0] - 2026-12-01

This release adds Open Knowledge Format (OKF) v0.3 support to `moonrockz/okf`
while keeping OKF v0.2 compatibility (`Options::v02()` and
`okf_v02_conformance()`). Concepts now default to `okf_version: "0.3"` with
blank value normalization, RFC 3339 timestamp parsing, typed `Verification`
events, current vs. historical trust tier calculation, fail-closed `stale_after`
freshness, `superseded_by` lifecycle resolution, non-concept Markdown
classification, default dot-path exclusion, root `index.md` metadata
preservation, URI percent-decoding, OKF path-field graph edges, Attested
Computation resolution and attestability checks, and OKF v0.3 conformance and
advisory rule sets.

This release also publishes `moonrockz/openspec-ext` with the portable
`html-design` OpenSpec schema and templates, introduces the
`mission-control-tools` CLI for shared OpenSpec setup and verification commands,
and upgrades the workspace toolchain to MoonBit 0.10.22.

### 🚀 Features

- Add shared OpenSpec extensions ([#22](https://github.com/moonrockz/mission-control/pull/22)) by @DamianReeves
- *(tools)* Add the mission-control-tools CLI with the shared OpenSpec commands ([#27](https://github.com/moonrockz/mission-control/pull/27)) by @DamianReeves
- *(tools)* Accept OpenSpec 1.16.x in openspec setup ([#30](https://github.com/moonrockz/mission-control/pull/30)) by @DamianReeves
- *(tools)* Accept OpenSpec 2.2.x in openspec setup ([#33](https://github.com/moonrockz/mission-control/pull/33)) by @DamianReeves
- *(okf)* Add OKF v0.3 support ([#36](https://github.com/moonrockz/mission-control/pull/36)) by @DamianReeves

### 🐛 Bug fixes

- *(openspec)* Align shared script conventions ([#23](https://github.com/moonrockz/mission-control/pull/23)) by @DamianReeves
- *(openspec-ext)* Move script imports into frontmatter for MoonBit 0.10.18 ([#24](https://github.com/moonrockz/mission-control/pull/24)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Propose the mission-control-tools CLI for the shared OpenSpec commands ([#26](https://github.com/moonrockz/mission-control/pull/26)) by @DamianReeves
- *(openspec)* Archive add-tools-cli ([#29](https://github.com/moonrockz/mission-control/pull/29)) by @DamianReeves
- *(openspec)* Release narrative design guidance in tools 0.1.2 ([#32](https://github.com/moonrockz/mission-control/pull/32)) by @DamianReeves

### 🏗️ Build and CI

- *(openspec-ext)* Move the shared script to moonbitlang/async 0.22.7 ([#25](https://github.com/moonrockz/mission-control/pull/25)) by @DamianReeves
- Upgrade MoonBit to 0.10.22 and update dependencies ([#35](https://github.com/moonrockz/mission-control/pull/35)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.1.0...v0.2.0

## [0.1.0] - 2026-10-25

This release adds `moonrockz/okf`, a module that reads, queries, checks and
edits Open Knowledge Format bundles. It stores bundles on the file system, in
the browser's origin private file system, with a worker fallback for Safari, and
in IndexedDB. Its OpenSpec profile imports and exports OpenSpec trees.

`moonrockz/ears` adds dialects and lexicons. A dialect adds modal verbs, subject
openers, system nouns, lead-in phrases and Markdown requirement headings, so the
parser accepts OpenSpec requirements. Without a dialect, it parses strict EARS
as before. `Lexicon::from_yaml` reads a lexicon file, and the okf OpenSpec
profile checks requirements as EARS with the project lexicon in
`openspec/ears.yaml`.

The libraries now use typed values in place of raw integers and texts. Change
your code as follows:

- `moonrockz/mdc`:
  - `BlockKind::Heading` holds a `HeadingLevel` (`H1` to `H6`) in place of an
    `Int`.
  - `Frontmatter::Frontmatter` raises `FrontmatterError` with the cases
    `InvalidYaml`, `NotAMapping` and `MultipleDocuments`, and
    `ParseError::InvalidFrontmatter` wraps it.
  - Source positions are `TextPosition` and `SourceRange` values.
    `Document::source_range` gives the source range of a location.
- `moonrockz/ears`:
  - `ParseError::EmptyClause` holds a `Keyword` (`Where`, `While`, `When` or
    `If`) in place of a text.
  - Parse errors carry their position as a `SentencePosition`.
  - `ParseError` has the new case `UnresolvedPronoun`.
  - `Trigger` is read-only.
  - `Requirement::system()` gives `String?`, because a requirement with a
    pronoun subject can have no system.
  - `SourceSpan` is removed. `Origin::Text` and `Origin::Markdown` hold an
    `@mdc.SourceRange`.
- `moonrockz/mission-control-contracts`:
  - `version()` gives a `Version` value.
  - `Command::Command(name)` and `Command::name()` replace `parse_command` and
    `command_name`. `Command::Command` raises `CommandError` for an unknown
    name.
- `moonrockz/mission-control-cli`: the `mission-control` command exits with 2
  for an unknown command.

### ⚠️ Breaking changes

- Moonrockz/mdc: BlockKind::Heading holds a HeadingLevel (H1 to H6) in place of Int; Frontmatter::Frontmatter raises FrontmatterError (InvalidYaml, NotAMapping, MultipleDocuments), and ParseError::InvalidFrontmatter wraps it. moonrockz/ears: ParseError::EmptyClause holds a Keyword in place of a string, parse errors carry a SentencePosition, and Trigger is read-only. moonrockz/mission-control-contracts: version() gives a Version value, and Command::Command(name) and Command::name() replace parse_command and command_name. The mission-control command exits with 2 for an unknown command. ([#16](https://github.com/moonrockz/mission-control/pull/16))
- *(ears)* Requirement::system() now gives String? instead of String. ParseError has a new case, UnresolvedPronoun. OpenSpecProfile is no longer built with OpenSpecProfile::{}; use OpenSpecProfile() or OpenSpecProfile::of_tree. ([#18](https://github.com/moonrockz/mission-control/pull/18))
- *(ears)* Moonrockz/ears removes SourceSpan. Origin::Text and Origin::Markdown hold an @mdc.SourceRange; use start_offset(), end_offset(), start().line() and start().column(). ([#20](https://github.com/moonrockz/mission-control/pull/20))

### 🚀 Features

- *(okf)* Add the moonrockz/okf module for Open Knowledge Format bundles ([#11](https://github.com/moonrockz/mission-control/pull/11)) by @DamianReeves
- *(okf)* Add browser write methods, a worker fallback and an IndexedDB store ([#17](https://github.com/moonrockz/mission-control/pull/17)) by @DamianReeves
- *(ears)* [**breaking**] Add EARS dialects and check OpenSpec requirements as EARS ([#18](https://github.com/moonrockz/mission-control/pull/18)) by @DamianReeves

### 🐛 Bug fixes

- *(okf)* Check edit, export and log inputs, and import the domain type guidance ([#13](https://github.com/moonrockz/mission-control/pull/13)) by @DamianReeves

### 🚜 Refactoring

- *(okf)* Apply domain types to the OKF module ([#15](https://github.com/moonrockz/mission-control/pull/15)) by @DamianReeves
- [**breaking**] Apply domain types to mdc, ears, contracts, the CLI and the scripts ([#16](https://github.com/moonrockz/mission-control/pull/16)) by @DamianReeves
- *(ears)* [**breaking**] Finish the domain type follow-ups before the 0.1.0 release ([#20](https://github.com/moonrockz/mission-control/pull/20)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Archive add-okf-module and propose browser storage options and EARS dialects ([#12](https://github.com/moonrockz/mission-control/pull/12)) by @DamianReeves
- *(openspec)* Propose domain types for okf and for the other libraries and tools ([#14](https://github.com/moonrockz/mission-control/pull/14)) by @DamianReeves
- *(openspec)* Archive add-ears-dialects ([#19](https://github.com/moonrockz/mission-control/pull/19)) by @DamianReeves

### 🏗️ Build and CI

- Set up OpenSpec for Claude, Codex, Cursor, Grok, Muse and Copilot ([#10](https://github.com/moonrockz/mission-control/pull/10)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.0.2...v0.1.0

## [0.0.2] - 2026-10-22

Moonbase is now Mission Control. The repository is `moonrockz/mission-control`,
and the command and the release assets are named `mission-control`. The
modules are now `moonrockz/mission-control-contracts`,
`moonrockz/mission-control-cli`, `moonrockz/mission-control-web`,
`moonrockz/mission-control-desktop`, `moonrockz/mdc` and `moonrockz/ears`.
Replace the `moonrockz/moonbase-*` dependencies with these names.

This repository no longer publishes `moonrockz/notebooks`. Use the module that
moonrockz/moon-lander publishes.

### 🐛 Bug fixes

- *(release)* Set the version in every version assertion ([#9](https://github.com/moonrockz/mission-control/pull/9)) by @DamianReeves

### 🚜 Refactoring

- Rename Moonbase to Mission Control ([#6](https://github.com/moonrockz/mission-control/pull/6)) by @DamianReeves

### 🏗️ Build and CI

- Remove the notebooks module, which moon-lander publishes ([#7](https://github.com/moonrockz/mission-control/pull/7)) by @DamianReeves

**Full changelog**: https://github.com/moonrockz/mission-control/compare/v0.0.1...v0.0.2

## [0.0.1] - 2026-10-19

Moonbase's first release publishes immutable Markdown documents and EARS
requirements alongside the shared contracts, CLI, web UI and desktop shell.
The independent `moonrockz/notebooks` module adds Jupyter and .NET Interactive
DIB models, format-specific inspection, and shared cursors, traversal and
immutable metadata. Jupyter support covers notebook schema 4.0 through 4.5,
including the format used by Python nbformat 5.11. Checked usage guides and
public API comments accompany the notebook packages.

### 🚀 Features

- Scaffold the Moonbase monorepo by @DamianReeves
- *(mdc)* Add immutable Markdown documents ([#1](https://github.com/moonrockz/Moonbase/pull/1)) by @DamianReeves
- *(mdc)* Add cursors and bottom-up reduction ([#2](https://github.com/moonrockz/Moonbase/pull/2)) by @DamianReeves
- *(ears)* Parse text and Markdown specifications ([#3](https://github.com/moonrockz/Moonbase/pull/3)) by @DamianReeves
- *(notebooks)* Add Jupyter and DIB notebook APIs ([#4](https://github.com/moonrockz/Moonbase/pull/4)) by @DamianReeves
