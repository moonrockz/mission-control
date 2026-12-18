---
title: Roadmaps and milestones
summary: Write your targets as documents, link the work that moves them, and record when one is reached.
order: 3
---
# Roadmaps and milestones

A plan in Mission Control has two parts, and each one has its own place:

| Part | Where it lives | Who changes it |
| --- | --- | --- |
| The targets: milestones, workstreams and roadmaps | Documents in a knowledge bundle | Your team, in a review |
| The work and the results | Records in the [workflow ledger](workflow-ledger.md) | A person, in the view or with a command |

There is no progress field to keep up to date. Mission Control counts the linked
work, and a milestone is reached only when a person records that result.

| Type | What it says |
| --- | --- |
| **Milestone** | One result with conditions that you can check |
| **Workstream** | A line of work that goes on after one milestone |
| **Roadmap** | The order of the milestones, with how sure you are of each one |

![Billing 2027 with two milestones in order and the work for Invoice corrections expanded](/assets/screenshots/roadmap.png)

## Write your first milestone

1. Add the milestone to a bundle, for example as `kb/corrections.md`:

   ```markdown
   ---
   type: Milestone
   title: Corrections without support
   id: self-corrections
   owner: Billing team
   target: 2027-02
   workstream: /invoices.md
   description: A customer corrects an invoice with no help.
   ---

   ## Conditions

   - A customer can correct the address of an open invoice.
   - The corrected invoice keeps a link to the first one.
   ```

2. Add the workstream as `kb/invoices.md`:

   ```markdown
   ---
   type: Workstream
   title: Invoices
   id: invoices
   owner: Billing team
   description: Everything that a customer does with an invoice.
   ---
   ```

3. Put the milestones in order in a roadmap, for example `kb/2027.md`:

   ```markdown
   ---
   type: Roadmap
   title: Billing 2027
   owner: Product team
   description: The order of the next results for billing.
   milestones:
     - milestone: /corrections.md
       confidence: medium
   ---
   ```

4. Add the three documents to the `index.md` of the bundle. Each entry repeats the
   description of its document:

   ```markdown
   * [Corrections without support](corrections.md) - A customer corrects an invoice with no help.
   * [Invoices](invoices.md) - Everything that a customer does with an invoice.
   * [Billing 2027](2027.md) - The order of the next results for billing.
   ```

5. Select the rules for plans in `mission-control.toml`:

   ```toml
   [kb]
   use = ["planning"]
   ```

6. Check the bundle in the main folder of the project:

   ```sh
   mission-control kb validate kb
   ```

> [!IMPORTANT]
> The `id` of a milestone is permanent, because the records of the ledger point to
> it. To drop a milestone, set `archived: true` in its document. Do not remove the
> document, and do not use its `id` again.

### The fields

| Field | Document | Value |
| --- | --- | --- |
| `id` | Milestone, Workstream | Lowercase letters, digits and hyphens |
| `owner` | All | A person or a team |
| `target` | Milestone | A day (`2027-02-15`) or a month (`2027-02`). Leave it out when there is no date. |
| `workstream` | Milestone | A link to the workstream |
| `products` | Milestone, Workstream | Links to the products that change |
| `milestones` | Roadmap | Links in order. Each one can have a `confidence` in your own words. |

A link is a path in the same bundle (`/invoices.md`), or it names a different
bundle: `kb:/corrections.md`. For a bundle in a mount, put the name of the mount
first: `shared:streams:/invoices.md`.

## Read the plan

Press `4` to open **Delivery**. **Roadmaps** shows plans across the suite.
Choose a project to narrow the list. Expand a roadmap and then a milestone
to see its work. The numbered line shows the order. A checkmark means someone
recorded that the team reached that milestone.

Open **Milestones** to see each milestone once, including those on no roadmap.
Choose **Work items**, **Open** or **Pull requests** to filter the attached work.
An item whose status is unknown stays in **Work items**. Select a roadmap name
to return to that milestone in the plan. Each roadmap can give the same
milestone a different position and confidence.

| Status | Meaning |
| --- | --- |
| **Open** | Nobody has recorded that it is reached |
| **Overdue** | The target is in the past, and it is not reached. A month ends on its last day. |
| **Reached** | The latest result is `Achieved`, with the name of the person and the date |
| **Unknown** | Mission Control cannot read the records. The view says why. |

Dates use the current day in UTC. Select a milestone to see its conditions, its
workstream and its work. **Open document** shows its source, and **Back** returns
to the same milestone.

![Invoice corrections in Milestones with the work item filters and linked GitHub milestone](/assets/screenshots/milestone-detail.png)

## Create a GitHub milestone

Sign in with `gh auth login` on the computer that runs Mission Control.
Use an account that can create milestones in the destination repository.

1. In **Delivery → Milestones**, open the milestone. Choose **Map this milestone**
   or **Edit mapping**, then **Create a GitHub milestone**.
2. Check the repository (`owner/name`), title, description and due date.
   Edit the copies for GitHub or clear either optional field. If the target
   is a month, choose a day or clear the date.
3. Select **Review**. Check the account and the text people with access to
   the repository will see. **Create on GitHub** publishes an open milestone.
4. Choose **Preview changes**, then **Save mapping** to link the new address
   in the local document. The original title, description, target and result stay intact.

If the connection drops, check the repository before trying again.
If the milestone exists, [map its address](#map-an-existing-github-milestone).

### Create from the terminal

```sh
mission-control planning create-github self-corrections --repo acme/billing --due 2027-02-15
```

Override the suggested values with `--title`, `--description` or `--due`.
Use `--description=` or `--due=` to leave that field out.
Review the output, then repeat the same command with the printed
`--confirm` reference within five minutes. The command prints the new
address and how to preview the local mapping.

## Map an existing GitHub milestone

A milestone works on its own. You can [link work directly](#link-the-work)
without connecting to an outside service. If your team already groups issues
in a GitHub milestone, you can count that work without linking each issue.

1. In **Delivery** → **Milestones**, select your milestone.
2. Choose **Map this milestone**. Select an open GitHub milestone or paste
   the full address under **Add by address**.
3. Select **Preview changes**. Check the file and the lines that change.
4. Select **Save mapping**. Commit the document to share it with your team.

The change adds a field to your local milestone document. GitHub stays unchanged.

```yaml
maps_to: ["https://github.com/acme/billing/milestone/7"]
```

Choose **Refresh** to read the latest issues and pull requests. Each item
counts once, even if you also linked it directly. If a read fails, check the
reason and the time of the last successful read. Incomplete counts can omit
work. Closing a GitHub milestone leaves the result in your plan unchanged.

To remove a mapping, choose **Edit mapping**, clear its checkbox, preview
the change and save. The milestone and its direct links remain.

### Map from the terminal

```sh
mission-control planning counterparts
mission-control planning map self-corrections https://github.com/acme/billing/milestone/7
mission-control planning unmap self-corrections https://github.com/acme/billing/milestone/7
```

Both `map` and `unmap` preview the edit. Run the confirmation command
printed with the preview. If the file changes, review the fresh preview
before you confirm again.

## Link the work

Work moves a milestone through a link. You can link an effort (such as a
campaign), a work item or a pull request. A pull request that comes through two
efforts counts one time.

![The Link work panel with a search field, a New campaign button and a reason for the link](/assets/screenshots/roadmap-link-work.png)

1. Open the milestone. Select **Link work** or **Change links** if it already has work.
2. Select each item that moves it. To link work that has no effort yet, select
   **New campaign…** and type its title.
3. Say why, and save. All links change together, or none of them.

**Undo** brings back the links from before the change.

### Ask an agent

Select **Find work with an agent**. The agent starts with the milestone, its
conditions and the work that Mission Control knows. Press Send, or change the
question first. You can also select a different agent before you send.

The agent can only read. Mission Control removes a suggestion that is not in your
list of work, and no link exists until you select **Link**. The link has your
name.

### Use commands

```sh
mission-control ledger effort edits --effort-kind campaign \
  --title "Invoice edits" --producer pm:alex --rationale "Build the corrections"
mission-control ledger link edits-1 --from effort:campaign:edits \
  --to milestone:self-corrections --relation contributes-to \
  --producer pm:alex --rationale "The first condition"
mission-control ledger link edits-2 --from pr:github.com/acme/billing#7 \
  --to effort:campaign:edits --relation contributes-to \
  --producer pm:alex --rationale "The form for the address"
```

A spelling mistake in the name of a milestone is refused, and the message gives
the names that exist.

## Record a result

When the conditions are true, select **Record a result**. Choose **Achieved**, say
how you checked the conditions, and save. Merged pull requests never reach a
milestone for you.

The same record as a command:

```sh
mission-control ledger observe --observation outcome \
  --subject milestone:self-corrections --status achieved \
  --summary "Three customers corrected an invoice" \
  --producer pm:alex --rationale "Checked each condition"
```

To correct a result, record a new one. The latest result counts, and the history
keeps the earlier ones.

## Share the links and the results

Links and results start in the **private records** on your machine. Publish them
to show them to your team. See
[Publish selected facts](workflow-ledger.md#7-publish-selected-facts-to-a-shared-git-journal).
Then select **Shared records** in the view. The two are never added together.

## Read the plan in a script

```sh
mission-control planning list
mission-control planning list --roadmap kb/2027.md
mission-control planning list --type milestone --format jsonl
mission-control planning list --scope published
```

With `--format jsonl`, each line is one record:
[`planning.roadmap`](../../apps/cli/schemas/planning.roadmap/0.1.json),
[`planning.milestone`](../../apps/cli/schemas/planning.milestone/0.1.json) or
[`planning.workstream`](../../apps/cli/schemas/planning.workstream/0.1.json).

## Use your own types

A team can have its own kind of milestone. Declare it in
`.mission-control/dictionary/types.ttl`:

```turtle
@prefix mc: <urn:mc:vocab#> .
@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
@prefix acme: <https://acme.example/terms#> .

acme:ReleaseGate a rdfs:Class ;
  rdfs:label "Release Gate" ;
  rdfs:comment "A milestone that blocks a release." ;
  rdfs:subClassOf mc:Milestone .
```

A document with `type: Release Gate` then has each rule and each view of a
milestone, and it keeps your name. `mission-control planning list --type "release
gate"` gives only these documents. The same is possible for `mc:Workstream` and
`mc:Roadmap`.

## When something is wrong

| The view says | What to do |
| --- | --- |
| This milestone has no id | Add an `id` to its document. Then work can point to it. |
| The id is also the id of a different document | Give one of the two documents a new `id`. |
| The records are damaged | Select **Repair records** on **Today** or **Roadmaps**, or follow [Repair damaged ledger records](damaged-records.md) to check and repair the private ledger. The documents stay complete, and nobody can add a link until the file is readable again. |
| A newer version of Mission Control wrote the records | The records are good. Update Mission Control. |
| This project does not share its records yet | [Select a branch for the shared journal](workflow-ledger.md#opt-in-branch-setup). |
