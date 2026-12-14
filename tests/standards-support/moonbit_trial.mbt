// Shared pure fixtures for the Mission Control MoonBit end-to-end trial
// (Campaign #184 Task 10.1 / Wave 7 Task 4.1).
//
// Uses real Mission Control functions (`apps/web/ui/components.mbt::bundle_kind_label`
// and `apps/web/knowledge/kb_live.mbt::kb_bundle_kind_label`) plus an unchanged
// historical copy (`legacy_bundle_kind_label`) so the DRY analyzer verifies
// change-scoped scoring without penalizing pre-existing repository debt.

///|
/// Real `bundle_kind_label` from `apps/web/ui/components.mbt`.
pub let moonbit_trial_components_src : String =
  #|///|
  #|pub fn bundle_kind_label(kind : @app.BundleKind) -> String {
  #|  match kind {
  #|    Okf(version~) => "OKF \{version}"
  #|    Folder => "Folder"
  #|  }
  #|}
  #|

///|
/// Real `kb_bundle_kind_label` duplicate from `apps/web/knowledge/kb_live.mbt`.
pub let moonbit_trial_kb_live_src : String =
  #|///|
  #|fn kb_bundle_kind_label(kind : @app.BundleKind) -> String {
  #|  match kind {
  #|    Okf(version~) => "OKF \{version}"
  #|    Folder => "Folder"
  #|  }
  #|}
  #|

///|
/// Pre-existing unchanged duplicate present on both base and candidate sides;
/// proves unchanged historical debt never penalizes `change_score`.
pub let moonbit_trial_legacy_debt_src : String =
  #|///|
  #|fn legacy_bundle_kind_label(kind : @app.BundleKind) -> String {
  #|  match kind {
  #|    Okf(version~) => "OKF \{version}"
  #|    Folder => "Folder"
  #|  }
  #|}
  #|

///|
/// Snapshot JSON modeling Mission Control's `components.mbt` + `kb_live.mbt`
/// duplicate alongside unchanged pre-existing repository debt.
pub fn moonbit_trial_dry_snapshot_json() -> String {
  let snap : Json = {
    "format": 1,
    "files": [
      {
        "side": "base",
        "repo": "mission-control",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000101",
        "path": "apps/web/ui/components.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/ui",
        "targets": ["js"],
        "text": moonbit_trial_components_src,
      },
      {
        "side": "base",
        "repo": "mission-control",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000102",
        "path": "apps/web/legacy/old_labels.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/legacy",
        "targets": ["js"],
        "dependencies": {
          "moonrockz/mission-control-web/ui": "allow:declared in moon.pkg",
        },
        "text": moonbit_trial_legacy_debt_src,
      },
      {
        "side": "candidate",
        "repo": "mission-control",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000101",
        "path": "apps/web/ui/components.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/ui",
        "targets": ["js"],
        "text": moonbit_trial_components_src,
      },
      {
        "side": "candidate",
        "repo": "mission-control",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000102",
        "path": "apps/web/legacy/old_labels.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/legacy",
        "targets": ["js"],
        "dependencies": {
          "moonrockz/mission-control-web/ui": "allow:declared in moon.pkg",
        },
        "text": moonbit_trial_legacy_debt_src,
      },
      {
        "side": "candidate",
        "repo": "mission-control",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000103",
        "path": "apps/web/knowledge/kb_live.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/knowledge",
        "targets": ["js"],
        "dependencies": {
          "moonrockz/mission-control-web/ui": "allow:declared in moon.pkg",
        },
        "text": moonbit_trial_kb_live_src,
      },
    ],
  }
  snap.stringify()
}

///|
/// Snapshot JSON containing only `components.mbt` and pre-existing unchanged
/// `old_labels.mbt` debt (zero new duplicates), proving unchanged historical
/// debt scores exactly `100` with `0` debit.
pub fn moonbit_trial_unchanged_debt_only_snapshot_json() -> String {
  let snap : Json = {
    "format": 1,
    "files": [
      {
        "side": "base",
        "repo": "mission-control",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000101",
        "path": "apps/web/ui/components.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/ui",
        "targets": ["js"],
        "text": moonbit_trial_components_src,
      },
      {
        "side": "base",
        "repo": "mission-control",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000102",
        "path": "apps/web/legacy/old_labels.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/legacy",
        "targets": ["js"],
        "dependencies": {
          "moonrockz/mission-control-web/ui": "allow:declared in moon.pkg",
        },
        "text": moonbit_trial_legacy_debt_src,
      },
      {
        "side": "candidate",
        "repo": "mission-control",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000101",
        "path": "apps/web/ui/components.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/ui",
        "targets": ["js"],
        "text": moonbit_trial_components_src,
      },
      {
        "side": "candidate",
        "repo": "mission-control",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000102",
        "path": "apps/web/legacy/old_labels.mbt",
        "language": "moonbit",
        "package_name": "moonrockz/mission-control-web/legacy",
        "targets": ["js"],
        "dependencies": {
          "moonrockz/mission-control-web/ui": "allow:declared in moon.pkg",
        },
        "text": moonbit_trial_legacy_debt_src,
      },
    ],
  }
  snap.stringify()
}

///|
/// Reviews fixture for the MoonBit trial: author `alice`, independent
/// accountable reviewer `bob` (tier 2), and informed observer `carol`.
pub fn moonbit_trial_reviews_fixture_json() -> String {
  (
    #|{
    #|  "workflow_owner": "lead",
    #|  "directory": {
    #|    "actors": [
    #|      { "id": "alice", "display_name": "Alice Author", "kind": "human", "active": true },
    #|      { "id": "bob", "display_name": "Bob Reviewer", "kind": "human", "active": true },
    #|      { "id": "carol", "display_name": "Carol Informed", "kind": "human", "active": true },
    #|      { "id": "lead", "display_name": "Lead Owner", "kind": "human", "active": true }
    #|    ],
    #|    "roles": [
    #|      { "role": "component-architect", "actor": "bob" },
    #|      { "role": "release-watcher", "actor": "carol" }
    #|    ]
    #|  },
    #|  "rules": [
    #|    {
    #|      "id": "rule-arch",
    #|      "policy_version": "v1",
    #|      "role": "accountable",
    #|      "target": { "kind": "role", "id": "component-architect" },
    #|      "participation": "any_member",
    #|      "required_tier": 2
    #|    },
    #|    {
    #|      "id": "rule-informed",
    #|      "policy_version": "v1",
    #|      "role": "informed",
    #|      "target": { "kind": "role", "id": "release-watcher" },
    #|      "participation": "any_member",
    #|      "required_tier": 1
    #|    }
    #|  ],
    #|  "requests": [
    #|    {
    #|      "id": "rev-trial-1",
    #|      "artifact_id": "bundle-label-cleanup",
    #|      "artifact_title": "Unify bundle kind labels",
    #|      "artifact_kind": "Proposal",
    #|      "artifact_path": "openspec/changes/bundle-label-cleanup/proposal.md",
    #|      "revision": "rev-001",
    #|      "author": "alice",
    #|      "authored_revision": "rev-001",
    #|      "required_tier": 2,
    #|      "activity": "review",
    #|      "history": []
    #|    }
    #|  ]
    #|}
  )
}
