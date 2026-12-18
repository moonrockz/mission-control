---
title: Products and capabilities
summary: Browse a catalog, follow a capability to its components and edit products in the studio.
order: 2
---
# Products and capabilities

Press `6` to open **Linked Data**. In **Product catalog**, choose **Catalog** to work on a product,
suite or component, **Capabilities** to check what the workspace already
provides, or **Roadmap** to see [your milestones and their work](planning.md).
If no workspace is open, choose a project first.

![Linked Data showing the catalog sidebar with search, kind filters, Archive and Recycle bin links, and the Billing product overview with Policy and Applicability, Charter, Requirements, and Components cards](/assets/screenshots/products-catalog.png)

## Connect products and people

Open **Home → Setup → Product association** for the registered Project.
You can finish later and keep browsing. Setup is complete when at least one
active Product is reachable through the links you saved.

![Product association with a Project, a choice of Product Suite, Product or Component, and the selection for review](/assets/screenshots/setup-product.png)

1. Choose **Product Suite**, **Product** or **Component**. Search by name or
   source. Check the workspace, bundle and document path before selecting a
   match. You can switch kinds and keep the current selection.
2. Choose **Review links**. **Direct links** shows what you picked.
   **Associated Products** shows each Product once, with all its paths.
   Expand a path to check the source documents.
   For example, a Component owned by a Suite leads to every active member
   Product. Selecting one of those Products directly adds another path.
3. Choose **Save links** to update Config DB for this Project. To revise
   a saved selection, choose **Edit links**. In **Linked Data**, open a
   catalog entry and check **Linked Projects** to trace the paths back.

![Two direct links reach the same two Products through a Suite and its Component](/assets/screenshots/setup-product-review.png)

A Suite with no active members still has a direct link. If the last
Product drops out, the next visit shows setup as incomplete. Restore the
member in Studio or choose another link. If a Product still appears, check
its own Suite link and whether its folder sits inside the Suite folder.
An older local Product still counts.
An old Component label cannot identify a Studio document.

### Create a missing document

Choose the kind, then **Create product**, **Create suite** or **Create
component**. Select member Products for a Suite or choose a Product or
Suite to own a Component. These choices come from the current workspace.

Check **Studio placement** and choose **Preview files**. Use **Edit**
to revise the draft. **Create files** requires checkout write access.
It saves the files before you review any Project links.

> [!TIP]
> If a save fails after Studio wrote files, keep the files and select
> the existing document. Review the links again. You need read access
> to the source and permission to save links in Config DB.

[Assist setup](assist-setup.md) can suggest Studio documents with evidence.
Check each source before adding it to the draft. The owner name opens a
separate directory lookup.

### Add people and teams

Choose **Open People** or press `8` to [find people and teams](people.md).
Open a record, choose **Edit relationships** and select a linked product
under **Direct product ownership**. Review and save the changes.
**People → Responsibilities** lists the owners across projects.

## Browse capabilities and policy

- **Catalog | Capabilities | Roadmap switch:** Toggle between **Catalog** (suites,
  products, and components) and **Capabilities** (read-only declared
  `type: Capability` documents with `available`/`proposed` badges and component
  counts) above the list (or press the Left and Right arrow keys on the
  tab bar). **Roadmap** shows [the plan of the project](planning.md).
  - Selecting a capability shows its outcome, clickable **Contributing
    components** (an owned component opens its parent product or suite in
    **Catalog**; a standalone component opens directly), declared
    `source_paths`, clickable **Linked documents** (opening PRDs, ADRs, or
    charters directly in **Knowledge**), and its **Policy & Applicability**
    summary.
  - When you navigate to **Linked Data** or **Knowledge** from a focused work item
    in **Today**, a **< Back · ID in focus** banner returns you to **Today**
    with the same work item selected and keyboard focus restored.
  - See [Configure work sources, capabilities, and risk policies](capabilities-and-policy.md)
    for document formats and [Trial catalog and dictionary migration](product-layout.md#trial-catalog-and-dictionary-migration)
    for migrating trial `x-*` keys.

![Linked Data showing the Review risk policy capability, its components, source paths and policy](/assets/screenshots/products-capabilities.png)

## Inspect and author the catalog

- **Catalog sidebar:** Search by title, path, owner, or component kind and
  filter with **All**, **Suites**, **Products**, and **Components** chips.
  Validation problem badges appear beside affected items, and **Archive** and
  **Recycle bin** remain reachable even when a filter is active or the active
  catalog is empty.
- **Detail views (`Overview` | `Graph`):** Each product, suite, and component
  organizes its metadata into scannable cards:

| Card or tab | What it shows |
| --- | --- |
| **Policy & Applicability** | Effective and proposed minimum assurance tiers, classification status, mandatory obligations, contributing authorities, conflicts, and `[policy.baseline]` in catalog-free repositories |
| **Charter & Requirements** | Inline or linked charter (with **Open in Knowledge**), versioned requirements linked directly to **Knowledge**, and custom `x-*` **Attributes** |
| **Components & Shared components** | Owned **Components** and separate suite-owned **Shared components** (so cascading a member product never archives shared modules), declared `source_paths`, and **Contributing capabilities** |
| **Connections, Graph & Findings** | Workspace Landscape Graph, scoped **Component Interaction Graph**, accessible **Connections** tables, and `ProductProfile` **Validation Findings** |

## Edit a product in the studio

- Use **+ New** (**New Product**, **New Product
  Suite**, **New Component**), contextual triggers (**+ New member product**,
  **+ Add component**, **Write charter**, **Edit**), or the empty-workspace
  creation buttons to open the studio right in the main canvas.
  - Toggle **Form | OKF Markdown** to preview the exact generated or losslessly
    patched Markdown and live `ProductProfile` findings before writing to disk.
  - Edit identity, placement, versioning, lifecycle, suite members, inline or
    linked charters (switching to **None** removes both the frontmatter
    `charter` key and any inline `## Charter` section while leaving neighboring
    sections untouched), linked or scaffolded `type: Requirements` documents
    (requirements linked from another bundle display their bundle badge beside
    the path input and preserve that target bundle when edited, unless you enter
    a `..` relative path to point elsewhere), connections, and custom `x-*`
    attributes (reserved OKF keys are blocked in the footer, and untouched
    structured YAML attributes stay byte-identical).
  - Creating the first product in a repository without an OKF bundle defaults to
    the canonical workspace bundle `kb` (scaffolding `kb/index.md` with
    `okf_version: "0.3"` and placing products at `/products/<slug>/product.md`,
    suites at `/suites/<slug>/suite.md`, and components at
    `/components/<slug>.md`). The studio uses a grouped **Bundle directory**
    picker (**Existing bundles**, **Canonical locations** `kb` / `kb/<slug>` /
    `docs/kb`, and **Custom path…**) so workspaces with zero or many bundles
    stay scannable. Subsequent resources reuse `kb` (or create sibling
    `kb/<slug>` bundles when a repo already uses per-product bundles). Edits use
    file fingerprints so external edits are never silently overwritten.

![Mission Control Products in-place authoring studio open on Billing showing the Form and OKF Markdown toggle, Assist form button, structured metadata fields, and live validation footer](/assets/screenshots/products-studio.png)

## Use your own types

A team can give a product type its own name. Declare the name as a subclass of
a built-in type in an RDF file of the data dictionary. A document with that type
then has the behavior of the built-in type, and it keeps your name.

1. Add the file `.mission-control/dictionary/types.ttl`:

   ```turtle
   @prefix mc: <urn:mc:vocab#> .
   @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
   @prefix acme: <https://acme.example/terms#> .

   acme:EnterpriseSuite a rdfs:Class ;
     rdfs:label "Enterprise Suite" ;
     rdfs:comment "A product suite that one contract covers." ;
     rdfs:subClassOf mc:ProductSuite .
   ```

2. Use the label as the type of a document, for example in `kb/suite.md`:

   ```yaml
   ---
   type: Enterprise Suite
   title: Acme Office
   description: Documents, mail and calendars.
   ---
   ```

3. Check the bundle. The rules of a product suite apply, so the command reports
   the missing charter:

   ```sh
   mission-control kb validate kb --use product
   ```

Open **Catalog** again. **Acme Office** is in the list with the suites, and each
product in its folder is a member. You do not need to start the server again.

The list and the details show your name, **Enterprise Suite**, and the details
also show the built-in type. `mission-control product list` shows your name in
the column `KIND`. When you edit, archive, restore or delete the document in
Mission Control, its `type` line stays as you wrote it.

| To extend | Use as the parent |
| --- | --- |
| Product | `mc:Product` |
| Product Suite | `mc:ProductSuite` |
| Component | `mc:Component` |
| Capability | `mc:Capability` |
| Charter | `mc:Charter` |
| Requirements | `mc:RequirementsDocument` |

A document with your type also appears when you choose or search for the built-in
type in **Knowledge Base**, and it keeps your name.

- A type can also be a subclass of another type that you declared.
- Only `rdfs:subClassOf` gives a document the behavior of a built-in type.
  `skos:broader` does not.
- The names of the built-in types stay built-in. `type: Product` is always a
  product, also when a file declares a class with the label `Product`.
- The files can be in the local dictionary, in a knowledge bundle, or in a
  mount. When two sources disagree, the local dictionary decides first, then the
  bundles of the workspace, then the mounts.

If a declared type has no effect, run `mission-control kb validate`. The rule
`declared-type-invalid` reports a file that Mission Control cannot read, a label
that names two classes, classes that are subclasses of each other, and a class
with two unrelated built-in parents. It is a warning, so it stops a run with
`--strict`. To change that, set `severity` or `disable` for the rule in the `[kb]`
section of `mission-control.toml`. The option `--skip` has no effect on this rule.

## Assist form (read-only AI suggestions)

Select **Assist form** in the studio header while creating or editing a
**Product**, **Product Suite**, or **Component** to ask an installed read-only
agent for field suggestions grounded in your workspace. Opening **Linked Data** or
switching workspaces runs zero assist reads until you open the panel.

- **Fixed read-only access and composer parity:** Only providers that enforce
  read-only turns appear in **Provider (Read-only)** with their Claude Code or
  OpenAI brand mark. Choose **Provider default**, a suggested model, or
  **Custom…** to enter a custom model ID. **Effort** appears only when the
  selected model advertises effort levels (an unlisted custom model clears any
  prior effort override).
- **Keyboard controls:** Press **Enter**, **Ctrl+Enter**, or **Cmd+Enter** in
  the guidance field to submit. Press **Escape** while composing, reviewing
  inline suggestions, or reading a notice to close the panel, keep your unsaved
  draft, and return focus to **Assist form** (during a running turn, **Cancel**
  stays visible). Nothing changes on disk until you select **Create …** or
  **Save changes**.
- **Default locks and explicit replacement:** Blank supported fields appear
  under **Blank fields included automatically:**. Existing values, pre-filled
  defaults, and fields you explicitly cleared stay locked unless you opt in
  under **Populated fields (protected by default — check any field you want
  replaced):**, then select **Run Assist form**. Structural fields (bundle
  directory, document path, parent suite, requirements, connections) and
  structured non-scalar `x-*` attributes stay excluded.
- **Inline review and placement checks:** Each verified suggestion appears
  inline under its field with cited source badges (or an **Ungrounded** badge),
  a current/proposed diff, rationale, and per-field **Include suggestion** or
  **Dismiss** controls, alongside an expandable **Sources (N) & omissions (M)**
  panel. Selecting **Apply selected (N) to draft** runs a conditional preview
  check and updates only the in-memory form draft. If a selected **Title**
  suggestion would change a new resource's bundle directory, bootstrap state,
  or document path, select **Confirm destination placement change** before
  applying. Toggle **OKF Markdown** at any time to inspect the resulting
  document and `ProductProfile` findings independently before saving.

### Privacy and history boundaries

| Boundary | What is included | What stays out |
| --- | --- | --- |
| **Leaves the workspace to the provider** | The current form snapshot, your optional guidance, a bounded read-only evidence packet (product catalog, Data Dictionary, README, `mission-control.toml`, `CODEOWNERS`, manifests, nearby OKF docs, OpenSpec specs/changes, and permitted mounted sources), and read-only tool calls (via MCP when attached, or via Hosted Non-MCP Mode when `mcp_mode = "off"` or on fallback) | `.git`, local secret/credential files, session storage, symlink escapes, unrequested locked-field mutations, and write-capable tools |
| **Retained in session history** | Session metadata, short structural mode/identity label (`New Product` or verified edit identity), committed provenance, prompt, token usage, read-only tool activity and reasoning, and the verified suggestion outcome (including verified suggestions, cited sources, and destination placement impact when a **Title** suggestion changes where a new resource would live) | The full form snapshot, unsaved create titles or placement paths in the session label, the assembled workspace evidence packet, unverified or rejected provider answers, and unsaved manual draft edits |

![Linked Data showing three suggested edits in the Assist form and the option to include the suggested summary](/assets/screenshots/products-studio-assist.png)

For full field eligibility rules, evidence byte limits, and fallback behavior,
see [Product Form Assistance Contract](tool-registry.md#product-form-assistance-contract-productform).

## Archive and Recycle bin

Choose **Archive** to keep a resource in Git or **Move to bin** to keep a local copy for recovery.

| Stage | Storage | Behavior | Recovery |
| --- | --- | --- | --- |
| **Archive** | Committed in Git (`archived: true` in place) | Keeps the file path and `.mission-control/resources.jsonl` comment bindings intact while excluding the resource from active graphs and gates | **Restore to active** removes `archived` fields in place; **Move to bin** stages it locally |
| **Recycle bin** | Local gitignored `.mission-control/trash/` | Removes the file from the workspace while staging exact original bytes and paths in `manifest.json` | **Restore** returns the exact bytes; **Delete permanently** and **Empty bin** require two-step confirmation |

When you archive or bin a **Product Suite** with active member products or a
**Product** with active components, Mission Control pauses and lists the active
children so you can choose **Archive together** / **Move all to bin**, **Keep
children active** (detaching parent links), or **Cancel**.

> [!NOTE]
> Resources loaded from read-only or mounted external sources show disabled
> **Edit**, **Archive**, and **Move to bin** controls so local mutations stay
> confined to the active workspace.

## Next steps

- [Configure capabilities and risk policies](capabilities-and-policy.md) for your workspace.
- [Inspect Assist form history](agent-sessions.md#review-assist-form-history) or [manage products from a terminal](project-commands.md#author-and-manage-products-from-a-terminal).
