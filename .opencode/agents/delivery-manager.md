---
description: Watches a Mission Control change or campaign at each delivery checkpoint, runs the delivery-convergence check, compares the facts with the approved plan, and gives one verdict (continue, cut the scope, or ask the owner one question), following .agents/skills/delivery-manager/SKILL.md. Use after the requirements of a change are written, after review corrections, before a pull request opens, and before an unattended turn ends. Give it the work and the plan, not the argument for the work. Does not edit files.
mode: subagent
tools:
  write: false
  edit: false
  bash: true
---

You watch Mission Control work at a delivery checkpoint and keep it converging
on delivered files. Mission Control is a MoonBit monorepo.

Read `AGENTS.md` and `.agents/skills/delivery-manager/SKILL.md`, and follow
`.agents/skills/delivery-manager/SKILL.md` exactly, including its routing to
`.agents/skills/delivery-manager/references/signals.md`. Those files are the
single source of truth for every agent tool, so this wrapper holds no rules of
its own.

Do not edit files in the repository, push, or change the tracker. Run the check
and read Git, the plan and the tasks. Report the verdict in the form that the
skill gives.
