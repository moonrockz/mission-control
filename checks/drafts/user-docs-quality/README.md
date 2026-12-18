# User documentation quality

Draft executable factory check that scores plain Markdown user documentation
directories (such as Mission Control's Telescope `docs/` site) against the same
sixteen core rules, thresholds, weights, and `A`–`F` grade bands as
`rules/user-docs.yaml` and `.agents/skills/user-docs/references/rubric-and-benchmarks.md`.

## Commands

Run from the repository root:

```shell
mise run checks -- draft user-docs-quality
```

Run directly with custom targets or floors:

```shell
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs --min-score 80
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs/guides/getting-started.md --min-score 90
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs --min-score 80 --min-doc-score 70 --json
```

## Options and exit codes

| Flag | Default | Meaning |
| --- | --- | --- |
| `--path <dir-or-file>` | `docs` | Target directory or Markdown file (`docs/assets` is skipped when scanning `docs`) |
| `--min-score <0..100>` | `80` | Minimum mean score (0–100) across scored documents |
| `--min-doc-score <0..100>` | none | Optional minimum score required for every individual document |
| `--json` | off | Emit draft format 1 JSON report on standard output |

- Exit `0`: zero `error` findings and scores meet the configured floor(s).
- Exit `1`: one or more `error` findings, score below floor, zero `.md` files found, symlink encountered, or I/O failure.
- Exit `2`: unknown flag or invalid argument (usage printed to standard error).

## Draft status and limits

This check is a **draft** under `checks/drafts/` per `SOFTWARE_FACTORY.md`
(Factory check lifecycle). Its thresholds and default floor (`80`, Grade `B`)
are initial estimates subject to trial feedback before any baseline promotion.

This check verifies structural readability and scannability. It does not prove
technical accuracy, runnable code examples, or tone empathy; those remain
qualitative review checks in `.agents/skills/user-docs/references/rubric-and-benchmarks.md`.
