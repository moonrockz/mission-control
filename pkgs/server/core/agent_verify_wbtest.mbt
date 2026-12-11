///|
fn empty_plan() -> @packs.RulePlan {
  @packs.RulePlan::merge([], @packs.PolicyLayer(), [])
}

///|
fn scoring_bundle_type(
  root_rel : String,
  files : Array[(String, String)],
  path : String,
) -> String? raise {
  let snap = OverlayBundleSnapshot(
    root_rel~,
    label=if root_rel.is_empty() { "." } else { root_rel },
    files=files[:],
    plan=empty_plan(),
  )
  guard build_scoring_bundle_from_files(snap, files, None, None) is Ok(input) else {
    fail("the bundle did not load")
  }
  guard input.bundle.document(@okf.BundlePath(path)) is Some(doc) else {
    fail("no document \{path}")
  }
  doc.metadata().text("type")
}

///|
test "a Spec Kit spec under a workspace-root bundle gets no OpenSpec type" {
  let files = [
    ("specs/001-bookmarks/spec.md", "# Feature Specification: Bookmarks\n"),
  ]
  assert_eq(scoring_bundle_type("", files, "specs/001-bookmarks/spec.md"), None)
}

///|
test "a spec of the openspec tree gets the OpenSpec type" {
  let files = [("openspec/specs/bookmarks/spec.md", "# Bookmarks\n")]
  assert_eq(
    scoring_bundle_type("openspec", files, "specs/bookmarks/spec.md"),
    Some("Requirements Specification"),
  )
}

///|
test "a bundle that uses the openspec profile gets OpenSpec types" {
  let files = [
    (
      "index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use:\n    - openspec\n---\n# Root\n",
    ),
    ("specs/bookmarks/spec.md", "# Bookmarks\n"),
  ]
  assert_eq(
    scoring_bundle_type("", files, "specs/bookmarks/spec.md"),
    Some("Requirements Specification"),
  )
}
