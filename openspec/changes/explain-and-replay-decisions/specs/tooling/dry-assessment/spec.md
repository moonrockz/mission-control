# Spec Delta

## ADDED Requirements

### Requirement: Cross-language end-to-end standards, DRY, and decision replay trials
The verification suite SHALL exercise the full pipeline from locked standards install through offline repeat, shared/local vocabulary lookup, DRY assessment, CLI/server Rego decision replay, and failed-update rollback in both Mission Control (MoonBit) and an isolated compiling Scala 3 consumer using its own toolchain, while keeping DRY strictly report-only until separately promoted under the factory check lifecycle.

#### Scenario: Mission Control MoonBit consumer runs install through rollback and decision replay
- **WHEN** the Mission Control end-to-end trial installs a locked standards bundle, assesses the `kb_live.mbt` / `components.mbt` copy and unchanged-debt fixtures, evaluates missing vs satisfied review approvals through `mc.decisions`, replays the decision in CLI and server, and simulates a failed bundle update
- **THEN** offline repeat install succeeds, local terms remain intact, the high DRY score holds on missing approval and passes after independent approval, CLI and server replay digests match, and the failed update rolls back cleanly

#### Scenario: Clean Scala 3 consumer runs install through rollback with real Scala toolchain
- **WHEN** an isolated Scala 3 consumer compiles its sources with the Scala 3 toolchain, installs the locked governance standards bundle from a Maven JAR without running scripts, verifies shared and local dictionary terms, runs DRY copy/clean/incomplete/parity assessments, replays mandatory and advisory Rego decisions, and triggers a failed update
- **THEN** Scala compilation succeeds, locked replay and rollback leave the working installation intact, intentional cross-language parity is preserved without penalty, and CLI decision replay holds on missing approval despite a 100/100 DRY score
