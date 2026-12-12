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
WHEN a user runs `mission-control product list [<project>] [--include-archived]`, the command SHALL call `list_products` on the server, SHALL print active products, suites, and standalone components (`NAME`, `KIND`, `VERSION`, `LIFECYCLE`, `OWNER`, `COMPONENTS`, `REQS`, `CHARTER`, `PROBLEMS`, `BUNDLE`), SHALL append archived items when `--include-archived` is passed, and SHALL open no view. WHERE `<project>` is omitted, it SHALL use the current folder's project.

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

#### Scenario: Include archived resources
- **WHEN** a user runs `mission-control product list --include-archived` inside a project with one active product and one archived component
- **THEN** the command prints both rows, marks the archived row as `archived`, and exits with 0

### Requirement: Product list in JSONL
WHEN a user runs `mission-control product list [<project>] [--include-archived] --format jsonl`, the command SHALL write one `product` record per declared product or suite (`kind` `"Product"` or `"Suite"`), then standalone components (`"Component"`), plus archived records marked `archived: true` when `--include-archived` is passed, in contract order, and SHALL exit with 0. WHERE no records exist, it SHALL write no lines and SHALL exit with 0.

#### Scenario: JSONL output for a declared product
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with one declared product
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Product"`, project ID, workspace ID, title, version, lifecycle, owner, bundle label, charter, requirements, connections, components, and problem count

#### Scenario: JSONL output for a standalone component bundle
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with only one standalone component
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Component"`, bundle label, charter, requirements, connections, and problem count, and the command exits with 0

#### Scenario: Empty JSONL list
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with zero declared products and zero standalone components
- **THEN** standard output is empty and the command exits with 0

#### Scenario: JSONL output with archived resources
- **WHEN** a user runs `mission-control product list --include-archived --format jsonl` for a project with one archived component
- **THEN** standard output includes one `product` record with `archived: true` and its `archived_at` and `archived_note` metadata

### Requirement: Unavailable products reply
IF the server gives an unavailable reply for `list_products`, THEN the command SHALL print the reason and SHALL exit with 1.

#### Scenario: Unavailable workspace
- **WHEN** the server returns an unavailable reply for `list_products`
- **THEN** the command prints the reason and exits with 1

### Requirement: Product create and update commands
WHEN a user runs `mission-control product create` or `mission-control product update`, the command SHALL invoke `save_product_resource` on the server (defaulting omitted `--bundle` to `kb` with canonical subfolder paths, and using the live fingerprint for updates), SHALL print the written files (or one `product-mutation` record under `--format jsonl`), and SHALL exit with 0 on `Applied` or 1 on conflict or refusal.

#### Scenario: Create product with omitted bundle defaults to canonical kb
- **WHEN** a user runs `mission-control product create --kind product --title "Billing Platform" --charter "Core invoicing"` in a project with no OKF bundle yet
- **THEN** the command creates `kb/index.md` and `kb/products/billing-platform/product.md`, prints the created files, and exits with 0

#### Scenario: Create first product bootstraps an explicit per-product OKF bundle
- **WHEN** a user runs `mission-control product create --kind product --title "Eventing Scala" --bundle kb/eventing-scala --charter "Event sourcing runtime"` in a project with no OKF bundle yet
- **THEN** the command creates `kb/eventing-scala/index.md` and `kb/eventing-scala/product.md`, prints the created files, and exits with 0

#### Scenario: Update preserves untouched frontmatter and emits JSONL
- **WHEN** a user runs `mission-control product update --bundle kb/billing --path /product.md --version 2.2.0 --format jsonl`
- **THEN** the command patches `version` losslessly, prints one `product-mutation` JSONL record naming the written file, and exits with 0

### Requirement: Product archive, restore, and bin commands
WHEN a user runs `mission-control product archive`, `mission-control product restore`, or `mission-control product bin`, the command SHALL invoke the matching server RPC with `--children refuse|cascade|detach` (default `refuse`), SHALL list active children and exit with 1 when blocked by active children, and SHALL print the result in text or `product-mutation` JSONL format and exit with 0 on success.

#### Scenario: Archive blocked by active children prints child names and exits 1
- **WHEN** a user runs `mission-control product archive --bundle kb/billing --path /product.md` while `Billing` has active components
- **THEN** the command prints the active component names, advises `--children cascade` or `--children detach`, and exits with 1

#### Scenario: Bin and restore round-trip from CLI
- **WHEN** a user runs `mission-control product bin --bundle kb/spike --path /product.md` and then `mission-control product restore --trash-id <id>`
- **THEN** both commands exit with 0 and `kb/spike/product.md` is restored to its original content

### Requirement: Product trash and purge commands
WHEN a user runs `mission-control product trash [<project>]`, the command SHALL list entries in `.mission-control/trash/` as a table or `product-trash` JSONL records. WHEN a user runs `mission-control product purge [<project>] (--trash-id <id> | --all)`, the command SHALL refuse with exit code 2 unless `--yes` is passed, and with `--yes` SHALL invoke `purge_product_trash`.

#### Scenario: Purge without --yes fails with usage exit code
- **WHEN** a user runs `mission-control product purge --all` without `--yes`
- **THEN** the command prints a usage error requiring `--yes`, deletes nothing, and exits with 2

#### Scenario: Purge with --yes removes trash entry
- **WHEN** a user runs `mission-control product purge --trash-id <id> --yes`
- **THEN** the command permanently deletes the staged entry and exits with 0
