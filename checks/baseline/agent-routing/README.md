# Agent routing

Checks the three-column agent routing tables in `AGENTS.md`. It requires exact
file spelling, a consistent skill per table, matching skill-only invocations,
and canonical references in Markdown or TOML wrapper instructions. It ignores
fenced examples and excludes wrapper metadata from the reference check.

Run from the repository root with `mise run checks` or `mise run validate:factory`.
The runner tests the fixtures before checking the repository. To propose a
replacement, copy this directory to `checks/drafts/agent-routing/` and trial it
with `mise run checks -- draft agent-routing`.

This check verifies declared references. It cannot prove that an agent follows
instructions, that a whole-table skill rename is intended, or that a prompt
has good semantics. Those remain review questions.

`fixtures/routes.feature` contains positive and defect cases. The filesystem
test also rejects case-only matches on a case-insensitive host.
