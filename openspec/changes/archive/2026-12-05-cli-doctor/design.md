# Design: CLI Diagnostics Command (`cli-doctor`)

## Architecture

```mermaid
flowchart LR
  ARGS["mission-control doctor [--fix] [--format text|jsonl]"] --> PARSE["Request::Doctor(DoctorRequest)"]
  PARSE --> RUN["apps/cli/command/doctor.mbt"]
  RUN --> ENV["1. Host environment check"]
  RUN --> CFG["2. Config & AppConfig check"]
  RUN --> MNT["3. WorkspaceMountsConfig check"]
  RUN --> WS["4. Local workspace layout check"]
  ENV --> OUT["Writer: text or doctor.check + doctor.summary JSONL"]
  CFG --> OUT
  MNT --> OUT
  WS --> OUT
```

## Key Design Decisions

1. **Deterministic, Purely Testable Checks**:
   - Every check runs strictly through `Host` (`host.config_files`, `host.env_vars`, `host.working_dir`, `host.platform`) with no hidden global filesystem calls so all diagnostic scenarios are 100% deterministic in unit tests across platforms.
2. **Typed JSONL Output + Draft-07 Schemas**:
   - `doctor.check` (`v: "0.1.0"`): `{ id, category, status ("pass"|"warn"|"fail"), summary, remediation? }`
   - `doctor.summary` (`v: "0.1.0"`): `{ passed, warned, failed, ok }`
   - Full encode/decode round-trip in `apps/cli/output/` and validated by `tests/cli-laws/`.
3. **Exit Code Contract**:
   - Exits `0` when `failed == 0` (even if `warned > 0`).
   - Exits `1` when `failed > 0`.
   - Exits `2` on unknown options or unexpected positional arguments.
