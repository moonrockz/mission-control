# Tasks: CLI Diagnostics Command (`cli-doctor`)

## 1. Shared Command Contract
- [x] 1.1 Add `Command::Doctor` (`doctor`, `mission-control.doctor`) to `pkgs/contracts/contract.mbt` and update `contract_wbtest.mbt`

## 2. CLI Request, Output Records & Schemas
- [x] 2.1 Add `DoctorRequest` and parser in `apps/cli/request/`
- [x] 2.2 Add `DoctorCheckRecord` (`doctor.check`) and `DoctorSummaryRecord` (`doctor.summary`) to `apps/cli/output/` with Draft-07 schemas in `apps/cli/schemas/doctor.check/0.1.json` and `apps/cli/schemas/doctor.summary/0.1.json`

## 3. Doctor Command Implementation & Verification
- [x] 3.1 Implement `apps/cli/command/doctor.mbt`, wire `execute.mbt` and `usage.mbt`, and add unit tests in `apps/cli/command/doctor_test.mbt`
- [x] 3.2 Run `moon info`, `mise run format`, `mise run web:bundle`, `mise run lint`, `mise run validate`, and `moon test`
