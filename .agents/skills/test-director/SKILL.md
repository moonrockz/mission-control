---
name: test-director
description: Directs Mission Control testing strategy, verification mode selection, and test execution discipline. Enforces Strict mode by default, permits opt-in Rapid Prototyping mode only on explicit user signal, and routes invariants, mode playbooks, and exact test commands to on-demand reference files.
---

# Mission Control Test Director (`test-director`)

This skill is the single source of truth for testing strategy, verification mode selection, and test execution across Mission Control. Every agent wrapper in `.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, and `.opencode/agents/`, and every per-tool `test-director` skill wrapper in `.claude/skills/`, `.cursor/skills/`, `.gemini/skills/`, `.github/skills/`, `.grok/skills/`, and `.opencode/skills/`, only points here. Change rules only under `.agents/skills/test-director/`.

## Verification modes

Mission Control uses two testing modes:

- **`Strict` (default):** Always active unless the user explicitly asks to switch. Applies to normal implementation, pre-push, pre-PR, CI parity, and release work.
- **`Rapid Prototyping` (opt-in only):** A fast inner loop for exploring an idea or iterating on one thin vertical slice. Enter this mode **only** when the user explicitly signals it (for example: "rapid prototyping", "fast inner loop", "prototype quickly", or "spike"). Never silently downgrade from `Strict` to `Rapid Prototyping`.

Every task that uses `Rapid Prototyping` MUST graduate back to `Strict` mode before you push to a pull request, merge, or tick an OpenSpec task complete.

## Progressive disclosure map

Keep context focused by reading only the reference files your task needs:

| When your task involves | Read |
| --- | --- |
| Invariants that apply in every mode (correctness, `--deny-warn`, security, isolation, graduation) | `.agents/skills/test-director/references/non-negotiables.md` |
| Default Strict mode requirements, multi-target laws, acceptance, browser, Rego, and pre-PR gates | `.agents/skills/test-director/references/strict-mode.md` |
| Opt-in Rapid Prototyping thin-slice rules, single-target / single-browser loops, and graduation checklist | `.agents/skills/test-director/references/rapid-prototyping-mode.md` |
| Workspace test suites, target restrictions, and exact inner-loop vs. strict commands | `.agents/skills/test-director/references/test-catalog-and-commands.md` |
| MoonBit architecture, DMMF, smart constructors, testing style, and `.mbtx` rules | `CODING_STANDARDS.md` |
| Monorepo workflow, bundle freshness, CI scope, and pre-push checks | `AGENTS.md` |
| Pre-PR code review checklist | `.agents/skills/code-review/SKILL.md` |

## Testing workflow

1. **Select the mode explicitly.** Start in `Strict` mode. Switch to `Rapid Prototyping` only when the user explicitly requests it.
2. **Enforce non-negotiables in every mode.** Read `.agents/skills/test-director/references/non-negotiables.md`. Never weaken assertions, ignore warnings, leak secrets, or skip formatting on commits.
3. **Run checks that match the active mode.**
   - In `Strict` mode, follow `.agents/skills/test-director/references/strict-mode.md`.
   - In `Rapid Prototyping` mode, follow `.agents/skills/test-director/references/rapid-prototyping-mode.md`.
   - Pick exact package, filter, and suite commands from `.agents/skills/test-director/references/test-catalog-and-commands.md`.
4. **Report scope and deferred checks honestly.** Whenever you run a narrowed check in `Rapid Prototyping` mode, state the active mode, the exact commands you ran, and every check deferred until graduation.
5. **Graduate before shipping.** Complete the Graduation Checklist in `.agents/skills/test-director/references/rapid-prototyping-mode.md` and pass the full `Strict` gates before pushing to a pull request, merging, or ticking tasks in `openspec/changes/<name>/tasks.md`.
