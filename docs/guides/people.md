---
title: People and teams
summary: Find a colleague, record a leadership role and see who owns a product.
order: 3
---
# People and teams

Press `8` or choose **People** on the left. You can start before you open a
project. The directory lives in Config DB and is shared across projects
in this instance.

![People showing the directory, team affiliations and leadership roles](/assets/screenshots/people-and-teams.png)

## Find a colleague or group

| Choose | To find |
| --- | --- |
| **Directory** | Individuals, their teams and roles |
| **Teams** | Members, leaders and products a team owns |
| **Organization** | Companies, foundations, organizations, lines of business and departments |
| **Roles** | Everyone who holds a leadership role and the group it covers |
| **Responsibilities** | Product owners and review requests in the current Home scope |

Search by name or identifier. Select a result to see its relationships.
Adding a person creates a directory record without sending an invitation
or creating a login. Use [Account](home.md#connect-your-own-account) for
your own verified identity and default persona.

## Assign a role

Suppose Sarah leads the Platform team and also oversees its technical
decisions. You can record both roles and change them independently.

1. In **Teams**, choose **Create a team** if Platform is missing.
   Enter its name, choose **Choose relationships**, then **Review changes**
   and **Save changes**. Select **Done**.
2. Open **Directory**. Select Sarah and **Edit relationships**, or choose
   **Add a person**. For a new person, enter a name and choose **Choose
   relationships**. Give people with the same name distinct identifiers.
3. Under **Organizational roles**, select **Team Lead** and **Engineering Lead**
   for Platform. Select **Membership** separately if Sarah belongs to the team.
4. Choose **Review changes**, check the additions and removals, then choose
   **Save changes**. Open **Roles** to check both assignments.

![Roles grouped by title with each person's team or department](/assets/screenshots/people-roles.png)

Select a relationship again to remove it. If the directory changed during
your edit, reload and review the current record before trying again.

Older versions cannot read leadership assignments or the two new persona
choices. Before downgrading, remove all leadership assignments. If you use
**Team Lead** or **Director of Product** in Account, choose an older persona
such as **Engineer**.

## Check responsibility

For product ownership, [link a product](products.md#connect-products-and-people)
first. Edit a person or team and select the product under **Direct product
ownership**. In **Responsibilities**, search by owner or product.

Review requests show the project, RACI role and assignment source. You may
see read-only requests. A delegated decision records who acted for whom.
[My reviews](home.md) shows the available actions. Recording a title or
choosing a persona grants no authority to approve a request.

## Next steps

- [Choose how Today prioritizes work](home.md#switch-today-personas).
- [Review the same directory from the terminal](project-commands.md#resume-setup).
- [Specify who participates in a workflow](workflow-packs.md#nested-sub-workflows-steps-roles-gates-and-model-hooks).
