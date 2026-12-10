# Spec Delta

## MODIFIED Requirements

### Requirement: Stop
WHEN a user stops an instance, the server SHALL accept no new call, SHALL let open calls finish for a maximum of 5 seconds, SHALL terminate all supervised analysis worker processes within that stop window before exit, and SHALL then end.

#### Scenario: Stop without open calls
- **WHEN** a user stops an instance that has no open call
- **THEN** the server ends and releases its port and its lock

#### Scenario: Stop with an active analysis worker
- **WHEN** a user stops an instance while an analysis worker process is idle or running a call
- **THEN** the server shuts down the worker within its stop grace period and leaves zero running analysis worker processes after exit

## ADDED Requirements

### Requirement: Hub responsiveness during workspace analysis
WHERE a worker starter is available, WHILE the server executes workspace analysis commands for a large workspace, the server hub SHALL continue to answer light commands (`app_info`, `list_workspace_sources`) and send SignalR keep-alive frames without dropping connected views.

#### Scenario: Light ping during heavy workspace load
- **WHEN** a server with a worker starter receives concurrent workspace analysis on a large workspace with multi-megabyte documents while another client polls `app_info`
- **THEN** the SignalR connection stays alive and `app_info` replies without waiting for the analysis to finish
