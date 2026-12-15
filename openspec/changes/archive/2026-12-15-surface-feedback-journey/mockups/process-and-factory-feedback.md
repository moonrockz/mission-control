# Process and software factory feedback

Working notes for Damian’s current feedback wave. Hold dispatch until Damian finishes gathering feedback. The items below distinguish requested outcomes from proposed implementation choices.

## First pilot · agreed

Damian agreed to use this entire feedback wave as the first real-world pilot of the continuous improvement loop. The wave is still collecting feedback. No work has been dispatched.

Use this brief to connect each original observation and its evidence to the agreed outcome, any resulting intent, delivery reference and verification result. Carry those links forward as the product gains support for the loop.

For the first return check on Mando, start in Plan for moonbase on main. Follow Share a resource into Process, select Review, switch between State Machine and BPMN 2.0, inspect the stage inputs and outputs, and return to Plan. Check that the labels are readable and the original work is still selected. Record the tested build and result. If anything fails, bring that evidence back to the same item for review.

## Process navigation

Damian favors the minimalist [interactive Process mockup](process-workflow.html). Attach this exact HTML to the eventual proposal and design, link it from both, and instruct implementers and reviewers to match its hierarchy, spacing, behavior and visual restraint using Mission Control’s theme tokens. Preserve all supported schemes, appearances, contrast settings, keyboard access and narrow layouts.

Move State Machine and BPMN 2.0 from the project’s Plan view into Process. The proposed design groups them as views of one Workflow alongside Automation and Improvements. Keep Board, Intents and Specifications in Plan. Let the existing workflow name open the diagram in context. Preserve the project, workspace, stage, change, view, in-progress work and return path. Check old links and existing automation entry points. Preserve the real Automation and Improvements experiences. Their empty screens in the prototype only illustrate navigation.

Use moonbase’s Share a resource workflow as the example. Keep labels readable, including when no authored short name exists. Select a stage to reveal its full wording and contract. Keep actionable problems, relevant counts and status visible where needed. Avoid repeating all nodes as chips, renderer branding, empty counters and repeated contract headings. Preserve accessible names and equivalent keyboard navigation.

## Software factory improvements

Damian wants proactive attention to visual clutter in the guidance and agents that create UI. He wants the performance engineering audit and independent review split adapted for UI/UX and for product management and ownership. Product stewardship includes championing the product, its experiences and the people using it across journeys.

### Proposed responsibilities

| Discipline | Audit the current experience | Independently review a proposed or implemented change |
| --- | --- | --- |
| UI and UX | Walk through the task with real content. Find competing actions, duplication, misleading hierarchy, clipped text, unclear states, keyboard and accessibility barriers. Suggest or prototype improvements within scope. | Compare evidence from the rendered result to the approved mockup and intended interactions. Check readability, focus, narrow widths, themes, contrast, empty states and recovery. Identify losses in usability even when the result looks cleaner. |
| Product management and ownership | Identify the user, goal and intended outcome. Follow the journey across perspectives and entry points. Find gaps, duplication and unmet needs. Prioritize improvements with evidence and make tradeoffs explicit. | Challenge whether the proposed change serves that goal, fits the product and preserves existing journeys. Test acceptance criteria, discoverability, continuity, scope and outcome evidence. Flag decisions for the product owner and record untested assumptions. |

Keep product stewardship active from discovery through post-delivery feedback. Have the responsible agent articulate who benefits, why the work matters, what can be deferred, and how to tell if it helped. Leave priority and scope decisions with the owner. Keep delivery management responsible for execution against the agreed plan.

### Proposed integration

- Update the existing UI designer and frontend guidance so authors catch clutter before review. For each visible label, ask what it helps a user decide, do, or recover from. Keep necessary instructions, safety cues, error messages and accessible names. Move secondary detail to selection or disclosure when it is still easy to find.
- Use the performance split as a model. Support read-only audits and explicitly scoped improvement work. Reviewers use a fresh context and remain read-only. An author cannot independently review their own change.
- Give each pair a shared, discipline-specific rubric with evidence for each judgment. Record the affected journey, observed behavior, impact, proposed remedy and verification. Distinguish unsupported assumptions and untested paths from passed checks. Treat a clean review as valid. Avoid arbitrary label limits or an automatic score gate.
- Put shared guidance in canonical skills, route from the factory map and agent instructions, and keep provider wrappers thin. Update relevant OpenSpec requirements alongside guidance. Suggest review triggers proportionate to impact rather than adding every role to every change.
- Exercise both pairs on the Process proposal. UI/UX should catch overlapping stage names and repeated labels while preserving access to contracts. Product should test whether a user starting in Plan can find the workflow, switch representations and return to the same work without losing context. A visually faithful result can still fail this journey.

## Continuous improvement through feedback

Damian wants the practice of reviewing changes, collecting feedback, refining it together, dispatching work and returning to the delivered experience reflected in Mission Control’s intrinsic concepts, processes and software factory. The following is a proposal for discussion. [Interactive feedback loop](improvement-loop.html) and [Process reference](process-workflow.html) should accompany the relevant proposal and design. Follow the approved experience with native components, schemes, contrast, keyboard operation and responsive layouts. The demonstration uses sample decisions and simulated delivery only.

### Vocabulary and relationships to settle

- Reuse Improvement observation for a sourced record of feedback. Distinguish the context in which someone noticed it from the subject they want improved. Keep the original author, wording, build, environment and permitted evidence. A person can report friction without knowing an implementation, owning repository or intent.
- Support general feedback and links to projects, products, components, capabilities, journeys, workflows, factory practices, specific runs or steps and existing intents. Preserve access boundaries when the experience and the responsible product span different projects. Capture links and attachments deliberately, with a preview of what will travel.
- Reuse Learning and Learning revision for a claim a person can accept, refine, combine, defer or dismiss against the evidence. Keep approval bound to the reviewed revision. A feedback wave is a working collection of observations and decisions. It imposes no campaign structure, landing wave, branch, PR or dispatch requirement.
- Link accepted outcomes to existing or new intents as appropriate. Allow multiple observations to inform an intent, and let one finding lead to separate product and factory changes. An improvement plan already means a workflow change evaluated through a run. Keep that path for trials. Route ordinary product changes through the normal intent, design and delivery flow.
- A verification result links the intended outcome and original journey to a delivered revision, environment, evidence and decision. Preserve earlier attempts. Reopen with linked evidence when a check fails. A merge makes work ready for verification.

### Placement and integration

- Capture in place through a shared Feedback action, command palette, CLI and agent conversations. Suggest editable context and return to the same task. Process → Improvements is the proposed workbench. Keep existing evidence, trials and adoption tools reachable. Home → Today surfaces only the current person’s next decisions or checks. Related records should be reachable from the affected subject and from Intent.
- Use the same underlying records in the UI and software factory. Offer a reusable review and feedback process before, during and after delivery. Auditors and independent reviewers can contribute observations. Human owners decide what to accept and what to dispatch. The dispatcher previews scope, outcome, destination, exact mockups and verification steps. Separate authority for dispatch, merge and any trial or promotion remains in effect.
- Return work to the original journey on a delivered build. Link the relevant thread, PR, build and result. Verify outcomes individually even when dispatched together. Show waits and failures honestly. A failed check adds evidence to the next review without duplicating work.
- Align the shared intrinsic vocabulary, project dictionary, intrinsic guidance, factory map and relevant OpenSpec contracts. The current workbench accepts work item, product, run and step targets. Broader subject support and links across scopes are new design work. Keep the simple path lightweight. Pilot using the moonbase diagram feedback and factory review changes.
