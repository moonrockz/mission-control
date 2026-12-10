---
type: Guide
title: Quickstart Guide
description: Install the CLI, run your first check, and inspect the result in two minutes.
doc_type: tutorial
---
# Quickstart Guide

Follow these steps to install the tool and run your first check.

## Prerequisites

- macOS, Linux, or Windows terminal
- A local Git repository

## Step 1: Install and check

1. Install the binary with `mise`.
2. Run a version check to confirm the setup.

```shell
mise use -g github:moonrockz/mission-control
mission-control version
```

> [!TIP]
> Pin the version in `.config/mise/config.toml` so your whole team uses the same release.

## Step 2: Inspect options

| Flag | Purpose |
| --- | --- |
| `--format jsonl` | Emit machine-readable findings |
| `--strict` | Treat warnings as failures |

![Terminal output showing a passing check](check-pass.png)
