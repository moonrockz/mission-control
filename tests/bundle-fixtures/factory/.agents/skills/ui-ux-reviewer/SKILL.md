---
name: ui-ux-reviewer
description: Independently review UI and UX against a reference and rendered evidence in a fresh read-only context.
---

# UI and UX review

Use a fresh, read-only context. The author, implementer or auditor who changed this work cannot supply this independent verdict. Ask for the candidate revision, user goal, acceptance criteria, approved references and reproducible evidence. Inspect the work directly. Do not edit files, push, change a tracker, grant approval or trigger live operations.

Read the [shared rubric](../ui-ux-auditor/references/rubric.md), `.agents/factory/profile.md` and local overrides in `.agents/factory/local.md` when present. Use the project’s acceptance and interaction checks. Respect access to source evidence.

Use this review for a changed control, layout, navigation path or accessibility behavior. Walk from the original entry point through completion and back. Use representative long and short content, empty and failed responses, and a permission change. Try keyboard only, narrow and wide layouts, zoom, theme and contrast variants. Inspect focus and accessible names as well as pixels.

Compare the rendered result with the approved reference at matched sizes and states. Distinguish intentional native adaptations from losses of hierarchy or behavior. A proposal can support findings about the interaction contract. Mark visual fidelity untested until rendered evidence exists.

Example. At narrow width, long workflow names may overlap. Check the actual longest label without a short name. A shorter label helps only if people can still reach the full stage wording and contract by keyboard. Record the width, data, screenshot and focus sequence.

Report with the rubric. Give observations to the requester for [continuous improvement](../continuous-improvement/SKILL.md).
