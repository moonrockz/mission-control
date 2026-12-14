---
title: Architecture overview
summary: How Mission Control separates its pure functional core from CLI, web, desktop and storage shells.
order: 1
---
# Architecture overview

Mission Control uses a functional core with an imperative shell. Domain models
parse raw inputs once at boundaries into immutable types with private fields,
and pass typed values through pure core modules.

## Layer stack

```layers
Applications | CLI, Rabbita web UI, Proton desktop app and tools CLI
Server | Server process with the web UI, on a pure core of rules
Profiles and extensions | knowledge/openspec profile and openspec-ext schema bundle
Knowledge and specification core | okf, ears, mdc and rego pure libraries
Shared contracts | Typed commands and workspace Version values
```

## Module graph

```mermaid
flowchart TB
  Contracts[pkgs/contracts]
  Server[pkgs/server]
  MDC[pkgs/mdc]
  EARS[pkgs/ears]
  OKF[pkgs/okf]
  Rego[pkgs/rego]
  Ext[apps/openspec-ext]
  CLI[apps/cli]
  Web[apps/web]
  Desktop[apps/desktop]
  DesktopHost[apps/desktop-host]
  Tools[apps/tools]

  MDC --> EARS
  MDC --> OKF
  EARS --> Knowledge[pkgs/knowledge]
  Rego --> Knowledge
  OKF --> Knowledge
  Knowledge --> CLI
  Knowledge --> Server
  OKF --> CLI
  Contracts --> Server
  Server --> CLI
  Contracts --> CLI
  Contracts --> Web
  Contracts --> Desktop
  Server --> Desktop
  Desktop --> CLI
  Desktop --> DesktopHost
  Server --> DesktopHost
  Contracts --> Ext
  Contracts --> Tools
  Ext --> Tools
```

## Design principles

1. **Parse, do not validate.** Smart constructors establish invariants once at
   the boundary and return typed `suberror` values on failure. For example,
   [`Version`](api:moonrockz/mission-control-contracts#Version) and
   [`Command`](api:moonrockz/mission-control-contracts#Command) keep invalid
   states unrepresentable.
2. **Pure domain code.** Core modules under `pkgs/` perform no filesystem,
   process or network I/O. Storage and index providers live behind async traits
   in `moonrockz/mission-control-knowledge/provider`. `pkgs/server` is a shell: it does I/O, and its
   rules are in the pure package `core`.
3. **Portable across four targets.** Every library builds and tests on `wasm`,
   `wasm-gc`, `js` and `native`. Target restrictions (such as `apps/web` on
   `js`, or native site tooling) are declared explicitly in `moon.pkg` with a
   comment explaining the reason.
4. **No browser engine in a normal build.** `apps/desktop-host` opens the
   window with Proton, which links CEF. It has its own `moon.work`, so a build,
   a test or a check of the workspace does not need the CEF SDK. The rules of
   the app are in `apps/desktop`, which has tests on each target.
5. **One shared workspace version.** All published modules share the version in
   the root `moon.mod`, checked by `mise run validate:versions`. Only
   `apps/tools` keeps its own binary release line (`tools-vX.Y.Z`).

## Example: reading typed contracts

```moonbit notest
let current = @contracts.version()
let cmd = @contracts.Command("version")
```

For full library usage and runnable examples, read the package guides under
**Packages** in the sidebar or browse the generated API reference.
