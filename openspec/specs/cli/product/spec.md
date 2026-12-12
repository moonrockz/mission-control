# cli/product Specification

## Purpose

Let a user, script, or agent list the declared products, product suites, and standalone components of a project from the command line using the same server `list_products` operation that the web UI calls.

```console
$ mission-control product list
NAME             KIND     VERSION  LIFECYCLE  OWNER         COMPONENTS  REQS  CHARTER  PROBLEMS  BUNDLE
Billing          product  2.1.0    active     finance-team  2           3     ok       0         kb/billing
payments-api     component -       active     payments      0           1     ok       1         kb/payments-api
```

## Requirements

### Requirement: Product list command
WHEN a user runs `mission-control product list [<project>]`, the command SHALL connect to or start the server, SHALL call `list_products` for the project's default workspace, SHALL print each product, suite, and standalone component as a text row (`NAME`, `KIND`, `VERSION`, `LIFECYCLE`, `OWNER`, `COMPONENTS`, `REQS`, `CHARTER`, `PROBLEMS`, `BUNDLE`), and SHALL open no view. WHERE `<project>` is omitted, the command SHALL use the current folder's project.

#### Scenario: Products of the current project
- **WHEN** a user runs `mission-control product list` inside a project whose knowledge bundle declares one product with two components and three requirements documents
- **THEN** the command prints one `product` row in contract order showing 2 components and 3 requirements and exits with 0

#### Scenario: Project with only standalone components
- **WHEN** a user runs `mission-control product list` inside a project whose bundle declares only a standalone `type: Component`
- **THEN** the command prints one `component` row for that standalone component and exits with 0

#### Scenario: Project with no declared products or components
- **WHEN** a user runs `mission-control product list` inside a project with zero `type: Product`, zero `type: Product Suite`, and zero `type: Component` resources
- **THEN** the command prints that no products are declared and exits with 0

#### Scenario: Unknown project
- **WHEN** a user runs `mission-control product list nope` and no project has that name
- **THEN** the command prints that the project is not in the list and exits with 1

### Requirement: Product list in JSONL
WHEN a user runs `mission-control product list [<project>] --format jsonl`, the command SHALL write one `product` record for each declared product or suite (`kind` `"Product"` or `"Suite"`) and then one `product` record for each standalone component (`kind` `"Component"`) in contract order, and SHALL exit with 0. WHERE the project has neither products nor standalone components, the command SHALL write no output lines and SHALL exit with 0.

#### Scenario: JSONL output for a declared product
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with one declared product
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Product"`, project ID, workspace ID, title, version, lifecycle, owner, bundle label, charter, requirements, connections, components, and problem count

#### Scenario: JSONL output for a standalone component bundle
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with only one standalone component
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Component"`, bundle label, charter, requirements, connections, and problem count, and the command exits with 0

#### Scenario: Empty JSONL list
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with zero declared products and zero standalone components
- **THEN** standard output is empty and the command exits with 0

### Requirement: Unavailable products reply
IF the server gives an unavailable reply for `list_products`, THEN the command SHALL print the reason and SHALL exit with 1.

#### Scenario: Unavailable workspace
- **WHEN** the server returns an unavailable reply for `list_products`
- **THEN** the command prints the reason and exits with 1
