# Change Proposal: CLI Environment, Configuration & Storage Diagnostics (`cli-doctor`)

## Why

Mission Control now layers host configuration, workspace mount trust rules, instance storage, and live OpenSpec/RDF/SDLC workspace features, yet users and automation lack a single diagnostic command to verify their environment, configuration layers, mount policy, and workspace readiness or repair safe local setup issues.

## What Changes

1. **Shared Command Contract (`pkgs/contracts`)**:
   - Add `Command::Doctor` (`mission-control doctor`, Proton ID `mission-control.doctor`) to `pkgs/contracts/contract.mbt`.
2. **CLI Request, JSONL Output & Schemas (`apps/cli`)**:
   - Add `DoctorRequest` (`fix : Bool`, `format : OutputFormat`) in `apps/cli/request/`.
   - Add `DoctorCheckRecord` (`doctor.check`) and `DoctorSummaryRecord` (`doctor.summary`) to `apps/cli/output/` with Draft-07 JSON schemas at `apps/cli/schemas/doctor.check/0.1.json` and `apps/cli/schemas/doctor.summary/0.1.json`.
   - Implement `apps/cli/command/doctor.mbt` running structured diagnostics across:
     1. **Environment**: working directory & host platform detection.
     2. **Configuration layers**: parses merged configuration (`load_config`, `AppConfig::load`), flagging syntax errors, unknown keys, and invalid values.
     3. **Workspace mounts**: validates `[workspace.mounts.*]` via `WorkspaceMountsConfig::load`, surfacing mount trust refusals and warnings.
     4. **Workspace structure**: inspects current directory for `openspec/`, `.mission-control/dictionary/`, and `.mission-control/workflow.toml` (reporting status and, with `--fix`, offering/recording remediation hints cleanly).
   - Exit with `0` when zero checks fail (warnings allowed) and `1` when any check has `status = "fail"`.

## Capabilities

### New Capabilities
- `cli/doctor`: `mission-control doctor [--fix] [--format text|jsonl]` diagnostic command with `doctor.check` and `doctor.summary` JSONL records.

### Modified Capabilities
- `contracts/commands`: Add `doctor` single command (`mission-control.doctor`).

## Impact

- `pkgs/contracts/`: Updated `contract.mbt`, `contract_wbtest.mbt`.
- `apps/cli/`: Updated `request/request.mbt`, `request/parse.mbt`, `output/record.mbt`, `output/encode.mbt`, `output/decode.mbt`, `output/output_test.mbt`, `command/execute.mbt`, `command/usage.mbt`, new `command/doctor.mbt` + `command/doctor_test.mbt`, new `schemas/doctor.check/0.1.json` + `schemas/doctor.summary/0.1.json`.
