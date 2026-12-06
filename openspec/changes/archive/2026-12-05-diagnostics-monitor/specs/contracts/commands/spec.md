## ADDED Requirements

### Requirement: Diagnostics contract commands and events
The contracts SHALL define typed `list_diagnostics` command and `diagnostic_recorded` event payloads (`DiagnosticSource`, `DiagnosticSeverity`, `DiagnosticEntry`, `DiagnosticsSnapshot`) that round-trip losslessly through JSON across all targets.

#### Scenario: Diagnostics snapshot and entry round-trip
- **WHEN** the server encodes a `DiagnosticsSnapshot` containing `DiagnosticEntry` records across `RpcCommand`, `ServerEvent`, and `AuthSession` sources and the UI decodes it
- **THEN** the decoded snapshot equals the original value

### Requirement: Activity monitor contract commands
The contracts SHALL define typed `list_activity`, `stop_instance`, and `instance_launch_link` commands and their request/response DTOs (`ActivityMonitorSnapshot`, `StopInstanceRequest`, `StopInstanceResult`, `LaunchInstanceLinkRequest`, `LaunchInstanceLinkResult`) that round-trip losslessly through JSON across all targets.

#### Scenario: Activity monitor snapshot and instance control round-trip
- **WHEN** the server encodes an `ActivityMonitorSnapshot`, `StopInstanceResult`, and `LaunchInstanceLinkResult` and the UI decodes them
- **THEN** each decoded value equals the original value
