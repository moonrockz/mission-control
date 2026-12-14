# Design

## Context

The 0.17.0 changelog introduces guided setup. Moonbase pins 0.16.0. The command on the path can depend on the current folder.

## Goals / Non-Goals

**Goals**

Let contributors discover an existing product with either CLI.

**Non-Goals**

Do not change the CLI or publish a new release.

## Decisions

### DOC-1. Check the installed command first

Run `mission-control setup --help` from the checkout. Document the guided path for builds that support it. For 0.16.0, register the folder and list products in one instance. This works even when the checkout selects a different binary than the global installation.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A user creates another product by mistake. | Show the existing product lookup and check for an unchanged checkout. |
