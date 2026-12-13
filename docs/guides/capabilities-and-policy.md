---
title: Configure work sources, capabilities, and risk policies
summary: Connect GitHub or local Jira fixtures to Today, declare product capabilities, and configure inherited assurance policies.
order: 13
---
# Configure work sources, capabilities, and risk policies

Mission Control links your personal work queue on **Today** to the products,
capabilities, and assurance policies in your repository. Everything is driven by
plain files inside your workspace so you can version, review, and test it
locally.

## Connect personal work sources

Add a `[work]` table to `mission-control.toml` (shared with your team) or
`mission-control.local.toml` (personal local override). These files stay
separate from `.mission-control/workflow.toml`, so saving workflow presets never
overwrites your work settings.

```toml
[work]
github_assignments = true
jira_fixture = "fixtures/jira.json"
actor = "ada"
```

| Key | Purpose |
| --- | --- |
| `github_assignments` | Set `true` to load open GitHub issues and pull requests **assigned** to your `gh` login. Pull requests only awaiting your review are not included. Defaults to `false`. |
| `jira_fixture` | Path to a local JSON fixture file inside the workspace (not a live Jira connection). Mission Control rejects paths outside the workspace and files larger than 1 MiB. |
| `actor` | Fallback actor name used to filter `jira_fixture` items when `gh` is disabled or unavailable. |

### Local Jira fixture format

Each fixture file is a JSON object with an `items` array (or a top-level JSON
array). Every item needs a non-empty `id` and `title`.

```json
{
  "items": [
    {
      "id": "NW-42",
      "title": "Connect risk policy card",
      "summary": "Show inherited assurance tiers on Today and Products.",
      "kind": "task",
      "status": "in_progress",
      "url": "https://jira.example.test/browse/NW-42",
      "assignee": "ada",
      "assignee_github": "ada-gh",
      "activity": "implement",
      "revision": "rev-42",
      "updated_at": "2026-12-12T15:00:00Z",
      "external_links": ["acme/northwind#42"],
      "product_path": "/products/billing/product.md",
      "capability_path": "/capabilities/policy-review.md",
      "component_path": "/shared/policy-engine.md",
      "linked_documents": ["kb/docs/policy-prd.md"]
    },
    {
      "id": "NW-99",
      "title": "Public triage checklist",
      "status": "open",
      "unassigned_visible": true
    }
  ]
}
```

- **Known actor** (authenticated `gh` login or configured `[work] actor`):
  Mission Control includes items whose `assignee` or `assignee_github` matches
  the actor.
- **Unknown actor** (no `gh` login and no `[work] actor`): Mission Control shows
  a read-only notice and surfaces only items marked `unassigned_visible: true`
  or `assigned_to_actor: true`.
- **Cross-source deduplication:** A GitHub item and a Jira fixture item merge
  into one row only when `external_links` names the peer (by URL, `owner/repo#N`,
  or `gh#N`) **and** both items share a non-empty `activity` and `revision`.

## Declare a product capability

A **Product capability** describes a user-facing outcome that spans one or more
components. Save it as a Markdown document inside an OKF bundle with
`type: Capability`:

```markdown
---
type: Capability
title: Review risk policy
description: Inspect inherited assurance tiers and shared components before shipping.
availability: proposed
components:
  - /shared/policy-engine.md
  - /products/billing/api.md
source_paths:
  - pkgs/policy
  - apps/billing/api
requirements:
  - /docs/policy-prd.md
---

# Review risk policy

Inspect inherited assurance tiers, mandatory obligations, and shared component
ownership before shipping changes.
```

| Field | Purpose |
| --- | --- |
| `type: Capability` | Marks the document as a read-only product capability in the **Capabilities** view and CLI JSONL output. |
| `description` | Shown in the **Outcome** card on the capability detail page. |
| `availability` | One of `available`, `proposed`, or a custom string. |
| `components` | Bundle-rooted paths to contributing `type: Component` documents. |
| `source_paths` | Workspace-relative source folders or files (do not use `sources`, which OKF reserves for document provenance). |
| `requirements` | Linked PRD, ADR, or `type: Requirements` documents opened directly in **Knowledge**. |

> [!NOTE]
> Upgrading from an earlier trial catalog that used `x-components`,
> `x-availability`, `x-source`, `x-risk-policy`, or `x-risk-classification`?
> See [Trial catalog and dictionary migration](product-layout.md#trial-catalog-and-dictionary-migration).

## Configure risk policies and classifications

Policies are monotone: a lower scope (product, component, or workflow activity)
can strengthen an assurance floor or add mandatory conditions, never weaken a
higher scope.

### Workspace baseline and workflow activities

Configure the default workspace floor in `mission-control.toml` under
`[policy.baseline]` and optional per-activity rules under
`[[policy.activities]]`. This works even in repositories with zero product
catalog documents.

```toml
[policy.baseline]
scheme = "impact-v1"
minimum_assurance = "separate-actors"
requires_classification = false
mandatory_conditions = []
rationale = "Default workspace assurance floor."

[[policy.activities]]
activity = "implement"
minimum_assurance = "independent-review"
mandatory_conditions = ["security-review"]
rationale = "Implementation changes require independent review."
```

Valid assurance tiers are:

| Tier | Accepted values |
| --- | --- |
| Tier 1 | `1` or `separate-actors` |
| Tier 2 | `2` or `independent-review` |
| Tier 3 | `3` or `independent-human-approval` |

### Suite, product, and component frontmatter

Add `risk_policy` to a suite, product, or component document to set category-based
or scalar floors, and add `risk_classification` to classify a component or
product:

```yaml
# On a Product Suite (e.g. kb/suite.md)
risk_policy:
  status: proposed
  scheme: impact-v1
  minimum-assurance:
    local: 1
    shared: 2
    critical: 3
  mandatory-conditions:
    shared: [independent-review-checklist]
    critical: [security-signoff]
```

```yaml
# On a Component (e.g. kb/shared/policy-engine.md)
risk_classification:
  scheme: impact-v1
  category: shared
  reason: Shared across all Northwind products.
```

- Set `status: proposed` to preview an upcoming policy floor without treating it
  as an active requirement yet.
- Prefix a condition with `!` (such as `!auto-merge`) to prohibit it; a
  simultaneous require and prohibit on the same condition is flagged as a policy
  conflict.
- Inspect the evaluated baseline from a terminal with
  `mission-control product list --include-baseline --format jsonl`.

## Configure review routing and approvals

Add an optional `[reviews]` table to `mission-control.toml` (team default) or
`mission-control.local.toml` (personal local override) to populate **Home / My
reviews** and enable live response persistence in
`.mission-control/reviews-history.jsonl`.

```toml
[reviews]
reviews_fixture = "fixtures/reviews.json"
actor = "ada"
```

| Key | Purpose |
| --- | --- |
| `reviews_fixture` | Path to a workspace-confined JSON review routing fixture (paths outside the workspace, symlinks escaping the root, and files over 1 MiB are rejected). |
| `actor` | Fallback actor ID when no authenticated GitHub login is available. Mission Control queries `gh` only when `[work] github_assignments = true` (off by default). Actor resolution checks, in order: (1) authenticated `gh` login (when `[work] github_assignments = true`), (2) `[reviews] actor`, (3) `[work] actor`, and (4) read-only mode (response actions disabled). |

### Review fixture format

A review fixture defines `workflow_owner` (fallback actor when a rule target
resolves to no active participant), `directory` (`actors`, `teams`, `roles`, and
`delegations`), `rules`, `requests`, and optional `notices`:

```json
{
  "workflow_owner": "owner-lead",
  "directory": {
    "actors": [
      {"id": "ada", "display_name": "Ada Lovelace", "kind": "human", "active": true},
      {"id": "sam", "display_name": "Sam Rivera", "kind": "human", "active": true}
    ],
    "teams": [{"team": "platform", "actor": "ada", "is_designated_contact": true}],
    "roles": [{"role": "component-architect", "actor": "ada"}],
    "delegations": []
  },
  "rules": [
    {
      "id": "rule-adr-08",
      "policy_version": "pol-v2",
      "role": "Accountable",
      "target": {"kind": "role", "id": "component-architect"},
      "participation": {"kind": "quorum", "required": 1},
      "required_tier": 1,
      "scope": {"artifact_ref": "ADR-08"},
      "rationale": "Component architect approves ADR-08"
    }
  ],
  "requests": [
    {
      "id": "req-adr-08",
      "artifact_id": "ADR-08",
      "artifact_title": "Append-only review history",
      "artifact_kind": "ADR",
      "revision": "v4",
      "author": "sam",
      "policy_version": "pol-v2",
      "required_tier": 1,
      "activity": "adr-approval",
      "previous_revision_label": "v3",
      "previous_revision_summary": "In-memory review state only.",
      "requested_change_summary": "Append-only JSONL history with lock.",
      "workflow_trail": "Architecture · ADR approval",
      "requester": "Sam",
      "question": "Approve append-only history?",
      "progress_effect": "Unblocks implementation after approval."
    }
  ],
  "notices": []
}
```

| Field | Allowed values and notes |
| --- | --- |
| `directory.actors[].kind` | `human` or `ai_agent` (defaults to `human` when omitted). |
| `directory.delegations[]` | `id`, `principal`, `delegate`, plus optional `role_filter`, `scope`, and `valid_until_ms` (epoch ms). |
| `rules[].role` | `Responsible`, `Accountable`, `Consulted`, or `Informed`. |
| `rules[].target.kind` | `person`, `team`, `role`, or `ai_agent` (paired with non-empty `id`). |
| `rules[].participation` | `"designated"`, `"any_member"`, `"all_members"`, `{"kind": "quorum", "required": <int >= 1>}`, or `{"kind": "role_combination", "required_roles": [...], "require_distinct_actors": true\|false}`. |
| `scope` keys | Optional matchers: `organization`, `suite`, `product`, `component`, `capability`, `stage`, `step`, `artifact_kind`, `artifact_ref`. |
| `required_tier` | `1` (`separate-actors`), `2` (`independent-review`), or `3` (`independent-human-approval`). |
| `extra_conditions` | Array of `separate-model-family`, `separate-provider`, `separate-supervisor`, `require-human-approval`. |
| `requests[].history[]` | Prior decision entries using the same JSON schema as `.mission-control/reviews-history.jsonl` (`schema_version: 1`, `request_id`, `artifact_revision`, `policy_version`, `idempotency_key`, `actual_actor`, `actor_authority_kind`, `represented_principal`, optional `delegation_id`, `selection_reason`, `authority_basis`, `response_kind`, `independence_verdict`, `independence_summary`, `note`, `recorded_at_ms`, optional `evaluated_tier`, `verified_conditions`, `held_roles`). |
| `notices[]` | Optional passive `Informed` notices (`id`, `artifact_id`, `artifact_title`, `artifact_kind`, `revision`, `workflow_trail`, `selection_reason`, `summary`, `recorded_at_ms`, optional `audience` list of actor IDs). |

Invalid actor kinds, unknown tiers, unknown `extra_conditions`, non-positive
quorums, or empty `required_roles` fail fixture loading with an explicit
diagnostic rather than silently weakening requirements.

- **Policy floor enforcement:** If `[policy.baseline]`, `[[policy.activities]]`,
  or the product catalog (`risk_policy` on linked suites, products, components,
  or capabilities) requires a higher assurance tier than a request's own
  `required_tier`, Mission Control raises the effective tier monotonically in
  both listing and submission and displays a **Policy floor** badge.
- **Append-only decision history:** Submitting a response appends one JSONL line
  to `.mission-control/reviews-history.jsonl` under a per-workspace lock (rejecting
  symlinks and files above 4 MiB) and ensures `.mission-control/.gitattributes`
  includes `*.jsonl merge=union`. Commit `.mission-control/reviews-history.jsonl`
  and `.mission-control/.gitattributes` to share audit history across branches,
  or keep them untracked during local trials. Re-submitting with the same
  `idempotency_key` and payload is idempotent; submitting against an older
  revision returns a stale-revision refresh without mutating the log.

## Evaluate and replay delivery decisions

Mission Control evaluates six mandatory gates (**Scorecard Floor**, **Error Findings**,
**Reading Packet Artifacts**, **Data Dictionary Hygiene**, **Task Completion**, and
actor-independent **Review Approvals**) alongside advisory DRY signals through one
pure Rego policy (`package mc.decisions`) shared by the server
(`read_workspace_decision`) and the CLI (`mission-control decision`).

```shell
# Evaluate a registered workspace (or one item via --item) and save decision.replay JSONL
mission-control decision evaluate --workspace my-service --format jsonl > decision.jsonl
mission-control decision evaluate --workspace my-service --item billing-fee --format jsonl

# Replay one or more recorded JSONL lines deterministically
mission-control decision replay --format jsonl < decision.jsonl

# Evaluate raw Rego input JSON from stdin (optionally against a custom --policy file)
mission-control decision evaluate --stdin --policy custom.rego --format jsonl < input.json
mission-control decision replay --policy custom.rego --format jsonl < decision.jsonl
```

Options:

- `--workspace REF`: Registered project/workspace name, ID, or path (mutually exclusive with `--stdin`).
- `--item SLUG`: Restrict `--workspace` evaluation to one intent item slug.
- `--instance NAME`: Target a specific Mission Control server instance (`--workspace` mode).
- `--stdin`: Read raw Rego input JSON from standard input (`evaluate` mode).
- `--policy PATH`: Override the built-in `mc.decisions` Rego policy (`--stdin` evaluation or `replay`; a record produced with `--policy` must be replayed with the same `--policy` or replay reports `PolicyVersionMismatch`).
- `--format text|jsonl`: Human-readable text (default) or `v: "0.1.0"` `decision.replay` JSONL records.

| Verification result | Exit code | Meaning |
| --- | --- | --- |
| `Verified` | `0` | Policy digest, hashed `canonical_input_json` digest, and recomputed `allow`/check verdicts match every recorded line. |
| `PolicyVersionMismatch` | `1` | The active Rego policy digest differs from the recorded `policy_digest`. |
| `InputDigestMismatch` | `1` | Hashing the recorded `canonical_input_json` produces a different `input_digest` than recorded. |
| `VerdictDrift` | `1` | Re-evaluating the canonical input produces a different `allow` verdict or check breakdown than recorded. |

Exit `0` from `evaluate` or `replay` does **not** mean the delivery is allowed:
both commands exit `0` for a valid `HOLD` verdict, so CI gates must read `allow`
from the output. Exit `1` also reports unreadable or invalid input, and exit `2`
reports a command usage error. Digests are deterministic FNV-1a drift-detection
fingerprints rather than cryptographic tamper-proof signatures.

- **Actor-independent gating:** Review approval checks evaluate every required
  non-`Informed` assignment regardless of who queries the workspace, re-check
  authorship on persisted history lines to reject forged self-approvals, and
  fail closed if `[reviews]` configuration or history has load problems.
- **Advisory DRY:** A high DRY score never overrides a missing independent
  review approval, and a low DRY score never blocks delivery on its own.

## Next steps

- [Explore the web UI](web-ui.md) to use **Today** perspectives, **My reviews**, **Focused work**, and **Products** **Capabilities**.
- [Record and audit domain terms](domain-terms.md) to align local terms with shared standards vocabularies.
- [Product layout and migration](product-layout.md#trial-catalog-and-dictionary-migration) to migrate trial `x-*` frontmatter keys safely.
