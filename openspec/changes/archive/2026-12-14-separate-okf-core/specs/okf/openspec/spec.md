## MODIFIED Requirements

### Requirement: OpenSpec projection without a line parser
The OpenSpec profile SHALL make its structured view, its checks and its EARS form check only from the resource views of its documents. The library SHALL give no public function that reads a specification, a spec delta or a task list from the lines of its text.

#### Scenario: Public functions of the package
- **WHEN** a caller reads the public interface of `moonrockz/mission-control-knowledge/openspec`
- **THEN** the interface has no function `parse_spec` and no function `parse_tasks`

#### Scenario: Findings of this repository
- **WHEN** a test validates the `openspec/` tree of this repository and the OpenSpec fixtures
- **THEN** the OpenSpec checks report the findings that the test recorded with the line parser before its removal
