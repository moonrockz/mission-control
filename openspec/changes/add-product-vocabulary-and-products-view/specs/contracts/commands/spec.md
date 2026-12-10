# Spec Delta

## ADDED Requirements

### Requirement: Products command
The contracts SHALL give one typed definition of the command `list_products`, which takes a `WorkspaceRef` and returns `WorkspaceProducts` (`Available` with declared products and suites, standalone components, connections, custom attributes, bundle problems, and `ProductProfile` findings, or `Unavailable` with a reason).

#### Scenario: Products reply round-trip
- **WHEN** the server encodes a `WorkspaceProducts` reply containing a product suite, versioned requirements, typed connections, and custom attributes as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One products operation for the UI and the CLI
- **WHEN** the UI and the CLI ask for the declared products of the same workspace
- **THEN** both call `list_products` and get the same products from the same server operation

### Requirement: Order of products and components
The contracts SHALL define total orders for declared products, components, connections, and attributes: products and components by title, `bundle_label`, and path; connections by `target_title`, `relation`, `protocol`, `target_bundle`, and `target_path`; attributes by `key`.

#### Scenario: Products ordered by title
- **WHEN** a caller orders declared products titled `Mission Control` and `Billing`
- **THEN** `Billing` is before `Mission Control`

#### Scenario: Components ordered by title, bundle, and path
- **WHEN** two components share title `api` in bundles `kb/auth` and `kb/billing`
- **THEN** `kb/auth` is before `kb/billing`

### Requirement: Transitive order of requirements documents
The contracts SHALL define a transitive total order for `ProductRequirementDoc`: valid ISO dates (`YYYY-MM-DD` or `YYYY-MM`) descending before invalid or undated entries, then SemVer-parsable versions descending before non-SemVer versions descending before unversioned entries, then title, `bundle_label`, and path.

#### Scenario: SemVer and non-SemVer versions stay transitive
- **WHEN** a caller compares undated requirements with versions `2.10.0`, `2.2.0`, and `2.15`
- **THEN** the order is strictly `2.10.0`, `2.2.0`, `2.15` because SemVer-parsable versions form a class before non-SemVer versions

#### Scenario: Valid ISO dates sort before invalid or missing dates
- **WHEN** a product has requirements with dates `Dec 2026`, `2026-11-01`, and `2026-12-09`
- **THEN** `2026-12-09` is first, `2026-11-01` is second, and `Dec 2026` is third

### Requirement: Dictionary display config in UI contracts
The contracts SHALL extend `WorkspaceUiConfig` with `dictionary : DictionaryDisplayConfig` (default `show_intrinsic = false`) plus `dictionary_source_kind` and `dictionary_source_origin` provenance, SHALL extend `UiConfigScopeInfo` with `configured_dictionary`, and SHALL let `SaveUiConfigRequest` save layout and dictionary sections independently so saving `[ui.dictionary]` writes no layout keys.

#### Scenario: UI config with dictionary display and provenance round-trips
- **WHEN** the server encodes a `WorkspaceUiConfig` with `dictionary.show_intrinsic = true` and `dictionary_source_kind = UserFile` as JSON and the UI decodes it
- **THEN** the decoded value matches the server value

#### Scenario: Legacy UI config JSON defaults show_intrinsic to false
- **WHEN** a client decodes a `WorkspaceUiConfig` JSON object that has no `dictionary` field
- **THEN** the decoded value has `dictionary.show_intrinsic = false` and `dictionary_source_kind = Default`

#### Scenario: Save dictionary section without layout keys
- **WHEN** a client sends a `SaveUiConfigRequest` containing only `dictionary` (`show_intrinsic = true`)
- **THEN** the server writes only `[ui.dictionary]` and writes no `ui.nav_panel` or `[ui.panels]` keys

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace`, `run`, and `product` nouns (including `workspace create`, `rename`, `reset`, and `delete`, `run list`, and `product list`), the `desktop` command with `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `product`, `web`, `desktop`, `status`, `stop`, `serve`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

#### Scenario: Run command
- **WHEN** a caller parses the command path `run list`
- **THEN** the result has the CLI path `run list` and the Proton ID `mission-control.run.list`

#### Scenario: Product command
- **WHEN** a caller parses the command path `product list`
- **THEN** the result has the CLI path `product list` and the Proton ID `mission-control.product.list`
