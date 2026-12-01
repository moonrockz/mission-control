# OKF test fixtures

Fixtures for the `moonrockz/okf` acceptance suites and laws. Do not edit them by hand; update them from their sources.

| Directory | Source | Commit | License |
| --- | --- | --- | --- |
| `okf-samples/acme_retail`, `okf-samples/ga4`, `okf-samples/crypto_bitcoin`, `okf-samples/stackoverflow` | [open-knowledge-format/open-knowledge-format](https://github.com/open-knowledge-format/open-knowledge-format) `bundles/` (OKF v0.3, without `viz.html`) | `527e81af` | Apache-2.0 |
| `okf-samples/golden/*.json` | Offline output of upstream `skills/okf-generate/scripts/validate.py --json --now 2026-10-23T00:00:00Z` and `skills/okf-consume/scripts/scan.py --json --now 2026-10-23T00:00:00Z` on each sample bundle (bundle paths normalized to bundle names) | `527e81af` | Apache-2.0 |
| `morphir/kb/bundles` | [finos/morphir](https://github.com/finos/morphir) `kb/bundles/` (OKF v0.2) | `ab8d5c91` | Apache-2.0 |
| `morphir/golden/*.json` | Output of the morphir CLI (`v0.4.0-beta.10`) at that commit: `morphir kb list --json`, `morphir kb check --json` and `morphir kb decision list --json`, run with `--kb kb` in this directory | `ab8d5c91` | Apache-2.0 |

The morphir copy leaves out the files at the root of `kb/` (`AGENTS.md`, `CLAUDE.md`, `CONTEXT.md`, `README.md`), because they are not part of a bundle. Links from the bundles to repository files outside `kb/` are broken in this copy; the golden `check.json` records them as `link-broken`.
