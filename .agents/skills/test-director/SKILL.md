---
name: test-director
description: Directs Mission Control testing strategy, verification mode selection, and test execution discipline. Enforces Strict mode by default, permits opt-in Focused (selected capability set) or Rapid Prototyping (fast inner loop) modes only on explicit user signal, and routes invariants, mode playbooks, and exact test commands to on-demand reference files.
---

# Mission Control Test Director (`test-director`)

This skill is the single source of truth for testing strategy, verification mode selection, and test execution across Mission Control. Every agent wrapper in `.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, and `.opencode/agents/`, and every per-tool `test-director` skill wrapper in `.claude/skills/`, `.cursor/skills/`, `.gemini/skills/`, `.github/skills/`, `.grok/skills/`, and `.opencode/skills/`, only points here. Change rules only under `.agents/skills/test-director/`.

## Verification modes

Mission Control uses three testing modes:

| Mode | Activation | Scope | Full integration & E2E |
| --- | --- | --- | --- |
| **`Strict`** | **Default** (always active unless user opts out) | Whole workspace, all 4 targets, laws, acceptance, lint, validate | Required: `check` (which runs `test:launch`, `test:rego-wasm` and `test:extension-kits`). `test:browser` and `test:scripts` when the change touches what the pre-push and pre-PR gate of `strict-mode.md` names for them; when a change touches the shell, a script, a generator or a test harness, run the local cross-platform check of section 6 of `CODING_STANDARDS.md` on your system and record the systems that ran it |
| **`Focused`** | **Opt-in** on explicit user signal + capability set | Full unit, boundary, multi-target law, and in-process acceptance rigor for the selected capability set | Deferred until graduation |
| **`Rapid Prototyping`** | **Opt-in** on explicit user signal | Fast inner loop on one thin vertical slice, single target, filtered tests, optional Chromium-only check | Deferred until graduation |

- Never silently downgrade from `Strict` to `Focused` or `Rapid Prototyping`.
- Every task that uses `Focused` or `Rapid Prototyping` MUST graduate back to `Strict` mode before you push to a pull request, merge, or tick an OpenSpec task complete.
- Each campaign flow of `SOFTWARE_FACTORY.md` has one exception. In the campaign flow with landing waves, a merge of a working branch into the integration branch of its landing wave is not the merge that needs `Strict`; the integration branch graduates before its pull request opens and before each later push. In the CI-optimized campaign flow, a squash wave is not the merge that needs `Strict`; the integration branch graduates before the final pull request opens and before each later push. The rules are in section 6 of `.agents/skills/test-director/references/non-negotiables.md`.

## Progressive disclosure map

Keep context focused by reading only the reference files your task needs:

| When your task involves | Read |
| --- | --- |
| Invariants that apply in every mode (correctness, `--deny-warn`, security, isolation, graduation) | `.agents/skills/test-director/references/non-negotiables.md` |
| Verification on the working branches and on the integration branch of a campaign | Section 6 of `.agents/skills/test-director/references/non-negotiables.md`, and `SOFTWARE_FACTORY.md` |
| Default Strict mode requirements, multi-target laws, acceptance, browser, Rego, and pre-PR gates | `.agents/skills/test-director/references/strict-mode.md` |
| Opt-in Focused mode for a selected capability set (full unit/boundary/law/in-process rigor, no full integration or E2E) | `.agents/skills/test-director/references/focused-mode.md` |
| Opt-in Rapid Prototyping thin-slice rules, single-target / single-browser loops, and graduation checklist | `.agents/skills/test-director/references/rapid-prototyping-mode.md` |
| Workspace test suites, target restrictions, and exact inner-loop, focused, and strict commands | `.agents/skills/test-director/references/test-catalog-and-commands.md` |
| Selecting `declare` interface contracts or formal proofs for pure invariants, or verifying changes that use them | `.agents/skills/test-director/references/contracts-and-proofs.md` |
| MoonBit architecture, DMMF, smart constructors, testing style, and `.mbtx` rules | `CODING_STANDARDS.md` |
| Monorepo workflow, bundle freshness, CI scope, and pre-push checks | `AGENTS.md` |
| Pre-PR code review checklist | `.agents/skills/code-review/SKILL.md` |

## Testing workflow

1. **Select the mode explicitly.** Start in `Strict` mode. Switch to `Focused` or `Rapid Prototyping` only when the user explicitly requests it.
2. **Enforce non-negotiables in every mode.** Read `.agents/skills/test-director/references/non-negotiables.md`. Never weaken assertions, ignore warnings, leak secrets, or skip formatting on commits.
3. **Run checks that match the active mode.**
   - In `Strict` mode, follow `.agents/skills/test-director/references/strict-mode.md`.
   - In `Focused` mode, follow `.agents/skills/test-director/references/focused-mode.md`.
   - In `Rapid Prototyping` mode, follow `.agents/skills/test-director/references/rapid-prototyping-mode.md`.
   - Pick exact package, filter, and suite commands from `.agents/skills/test-director/references/test-catalog-and-commands.md`.
4. **Report scope and deferred checks honestly.** Whenever you run narrowed checks in `Focused` or `Rapid Prototyping` mode, state the active mode, the selected capability set or slice, the exact commands you ran, and every check deferred until graduation.
5. **Graduate before shipping.** Complete the mode's Graduation Checklist (`focused-mode.md` or `rapid-prototyping-mode.md`) and pass the full `Strict` gates before pushing to a pull request, merging, or ticking tasks in `openspec/changes/<name>/tasks.md`. In the campaign flow, the integration branch of the landing wave graduates, as the campaign flow exception in `non-negotiables.md` says.
