# Spec Delta

## ADDED Requirements

### Requirement: Cross-language end-to-end standards, DRY, and decision replay trials
The verification suite SHALL exercise the full pipeline from locked standards install through offline repeat, shared/local vocabulary lookup, DRY assessment, CLI/server Rego decision replay, and failed-update rollback in both Mission Control (MoonBit, via `mise run test`) and an isolated compiling Scala 3 consumer (via `mise run test:scala-consumer` and `mise run test:extension-kits` using pinned `scala-cli` and `java`), keeping DRY strictly report-only.

#### Scenario: Mission Control MoonBit consumer runs install through rollback and decision replay
- **WHEN** the Mission Control end-to-end trial installs a locked standards bundle, assesses the `kb_live.mbt` / `components.mbt` copy (`80` / `92`, score `90`) and unchanged-debt (`debit = 0`, score `100`) fixtures, evaluates missing vs satisfied review approvals through `mc.decisions`, replays the decision in CLI and server, and simulates a failed bundle update
- **THEN** offline repeat install succeeds, local terms remain intact, the high DRY score holds on missing approval and passes after independent approval, CLI and server replay digests match, and the failed update rolls back cleanly

#### Scenario: Clean Scala 3 consumer runs install through rollback with pinned Scala toolchain
- **WHEN** `mise run test:scala-consumer` compiles an isolated Scala 3 consumer with pinned `scala-cli`, installs the locked governance standards bundle from a Maven JAR without running scripts, verifies shared and local dictionary terms, runs DRY copy/clean/incomplete/parity assessments, replays mandatory and advisory Rego decisions, and triggers a failed update
- **THEN** Scala compilation succeeds, locked replay and rollback leave the working installation intact, intentional cross-language parity is preserved without penalty or reuse advisory, and CLI decision replay holds on missing approval despite a 100/100 DRY score
