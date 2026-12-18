// The change of the field `maps_to` of a milestone document
// (`map-github-milestones`, tasks 3.5 and 4.1).

///|
async fn CounterpartCase::preview(
  self : CounterpartCase,
  milestone : String,
  add~ : ReadOnlyArray[String] = [],
  remove~ : ReadOnlyArray[String] = [],
) -> (@app.MilestoneMappingRequest, @app.MilestoneMapping) {
  let change : @app.MilestoneMappingRequest = {
    workspace: self.workspace,
    milestone,
    add,
    remove,
  }
  (change, self.app.preview_milestone_mapping(change))
}

///|
async fn text_of_file(path : String) -> String {
  @fs.read_file(path).text()
}

///|
async test "a person maps a milestone to a second platform and removes the mapping" {
  let original = milestone_text("Beta", "beta", fields="# My note\n")
  with_counterparts([("beta.md", original)], async fn(case) {
    let file = "\{case.folder}/kb/beta.md"
    case.versions.answer_with(1, items=[outside_item("A")])
    case.versions.answer_with(2, items=[], state=Closed)
    guard case.app.list_counterpart_choices({
        workspace: case.workspace,
        from: None,
      })
      is Platforms(platforms) else {
      fail("no platforms")
    }
    assert_eq(platforms.length(), 2)
    // The folder has no remote on GitHub, and the other platform has its list.
    assert_true(platforms[0].offer is NotOffered(_))
    assert_eq(platforms[1].platform, "Test version")
    assert_eq(
      platforms[1].offer,
      Offered(
        place="billing",
        choices=[
          { address: version_address(1), title: "Version 1", due: None, },
        ],
        more=false,
      ),
    )
    // The address has a `/` at the end, and the document gets the standard form.
    let (change, reply) = case.preview("kb:/beta.md", add=[
      version_address(1) + "/",
    ])
    guard reply is Ready(preview) else { fail(@debug.to_string(reply)) }
    assert_eq(preview.file, "kb/beta.md")
    assert_eq(preview.before, [])
    assert_eq(preview.after, ["maps_to: [\"\{version_address(1)}\"]"])
    guard preview.added is [added] else { fail("not one address") }
    assert_eq(added.address, version_address(1))
    assert_eq(added.platform, Some("Test version"))
    assert_eq(added.check, Found(title="Version 1", state=Open))
    assert_eq(text_of_file(file), original)
    let saved = case.app.save_milestone_mapping({
      change,
      expected_fingerprint: preview.fingerprint,
    })
    assert_eq(saved, Saved("kb/beta.md"))
    assert_eq(
      text_of_file(file).replace(
        old="maps_to: [\"\{version_address(1)}\"]\n",
        new="",
      ),
      original,
    )
    case.refresh(which=Old)
    assert_eq(counted(case.milestone("kb:/beta.md")), (1, 0, 0))
    // The same change again has nothing to do.
    assert_eq(
      case.preview("kb:/beta.md", add=[version_address(1)]).1,
      Unchanged,
    )
    // Without the last address, the field goes away.
    let (change, reply) = case.preview("kb:/beta.md", remove=[
      version_address(1),
    ])
    guard reply is Ready(preview) else { fail(@debug.to_string(reply)) }
    assert_eq(preview.after, [])
    assert_eq(
      case.app.save_milestone_mapping({
        change,
        expected_fingerprint: preview.fingerprint,
      }),
      Saved("kb/beta.md"),
    )
    assert_eq(text_of_file(file), original)
    assert_eq(case.milestone("kb:/beta.md").counterparts, [])
  })
}

///|
async test "a document that changed after the preview is not written" {
  with_counterparts([("beta.md", milestone_text("Beta", "beta"))], async fn(
    case,
  ) {
    let file = "\{case.folder}/kb/beta.md"
    let (change, reply) = case.preview("kb:/beta.md", add=[
      version_address(9),
      "https://other.example/1",
    ])
    guard reply is Ready(preview) else { fail(@debug.to_string(reply)) }
    // Nobody could check the two addresses, and the change is still possible.
    guard preview.added is [known, unknown] else { fail("not two addresses") }
    assert_eq(known.platform, Some("Test version"))
    assert_eq(known.check, NotChecked("The tracker has no such version."))
    assert_eq(unknown.platform, None)
    assert_true(unknown.check is NotChecked(_))
    let edited = milestone_text("Beta of the team", "beta")
    put_text(file, edited)
    let reply = case.app.save_milestone_mapping({
      change,
      expected_fingerprint: preview.fingerprint,
    })
    guard reply is NotSaved(Ready(next)) else { fail(@debug.to_string(reply)) }
    assert_eq(text_of_file(file), edited)
    assert_not_eq(next.fingerprint, preview.fingerprint)
    assert_eq(
      case.app.save_milestone_mapping({
        change,
        expected_fingerprint: next.fingerprint,
      }),
      Saved("kb/beta.md"),
    )
    assert_true(text_of_file(file).contains("Beta of the team"))
  })
}

///|
async test "a change that is not possible writes nothing and says why" {
  with_counterparts([("beta.md", milestone_text("Beta", "beta"))], async fn(
    case,
  ) {
    let file = "\{case.folder}/kb/beta.md"
    let before = text_of_file(file)
    for
      item in [
        ("kb:/beta.md", "tracker.example/versions/1", "is not an address"),
        ("kb:/gone.md", version_address(1), "no active milestone"),
      ] {
      let (milestone, address, words) = item
      guard case.preview(milestone, add=[address]).1 is Refused(reason) else {
        fail("a preview for \{address}")
      }
      assert_true(reason.contains(words), msg=reason)
    }
    case.app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
      case.workspace.workspace.to_string(),
    ])
    let (change, reply) = case.preview("kb:/beta.md", add=[version_address(1)])
    guard reply is ReadOnly(lines~, ..) else { fail(@debug.to_string(reply)) }
    assert_eq(lines, ["maps_to: [\"\{version_address(1)}\"]"])
    assert_true(
      case.app.save_milestone_mapping({
        change,
        expected_fingerprint: "sha256-x",
      })
      is NotSaved(ReadOnly(..)),
    )
    assert_eq(text_of_file(file), before)
  })
}

///|
async test "a symbolic link is not a document that the server writes" {
  // A symbolic link needs a right that a Windows user does not have.
  guard !(@async.platform is Windows) else { return }
  let original = milestone_text("Beta", "beta")
  with_counterparts([("beta.md", original)], async fn(case) {
    let file = "\{case.folder}/kb/beta.md"
    let outside = "\{case.folder}/outside.md"
    put_text(outside, original)
    @fs.remove(file)
    assert_eq(@process.run("ln", ["-s", outside, file]), 0)
    let (change, reply) = case.preview("kb:/beta.md", add=[version_address(1)])
    assert_false(reply is Ready(_))
    let saved = case.app.save_milestone_mapping({
      change,
      expected_fingerprint: "sha256-x",
    })
    assert_true(saved is NotSaved(_))
    assert_eq(text_of_file(outside), original)
  })
}

///|
async test "a milestone of a mount gives the lines to copy" {
  with_counterparts([("beta.md", milestone_text("Beta", "beta"))], async fn(
    case,
  ) {
    let mount = "\{case.user_folder}/shared-plans"
    @fs.mkdir(mount)
    put_text(
      "\{mount}/index.md",
      "---\nokf_version: \"0.3\"\ntitle: Shared\n---\n* [Gate](gate.md) - Text.\n",
    )
    let original = milestone_text(
      "Gate",
      "gate",
      fields="maps_to: https://tracker.example/versions/1\n",
    )
    put_text("\{mount}/gate.md", original)
    put_text(
      "\{case.user_folder}/mission-control.toml",
      "[workspace.mounts.shared]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"\{mount.replace_all(old="\\", new="/")}\"\naccess = \"read-only\"\n",
    )
    let (change, reply) = case.preview("shared:/gate.md", add=[
      version_address(2),
    ])
    guard reply is ReadOnly(reason~, lines~) else {
      fail(@debug.to_string(reply))
    }
    assert_true(reason.contains("read-only"))
    assert_eq(lines, [
      "maps_to: [\"\{version_address(1)}\", \"\{version_address(2)}\"]",
    ])
    assert_true(
      case.app.save_milestone_mapping({
        change,
        expected_fingerprint: "sha256-x",
      })
      is NotSaved(ReadOnly(..)),
    )
    assert_eq(text_of_file("\{mount}/gate.md"), original)
  })
}

///|
async test "a declared kind of milestone can be mapped and counted" {
  let gate = "---\ntype: Release Gate\ntitle: Gate\nid: gate\ndescription: Text.\n---\n\n## Conditions\n\n- One.\n"
  with_counterparts([("gate.md", gate)], async fn(case) {
    @fs.mkdir("\{case.folder}/.mission-control")
    @fs.mkdir("\{case.folder}/.mission-control/dictionary")
    put_text(
      "\{case.folder}/.mission-control/dictionary/local.ttl",
      "@prefix mc: <urn:mc:vocab#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n<urn:acme:ReleaseGate> a rdfs:Class ; rdfs:subClassOf mc:Milestone ; skos:prefLabel \"Release Gate\"@en .\n",
    )
    case.versions.answer_with(5, items=[outside_item("G1"), outside_pull(9)])
    let (change, reply) = case.preview("kb:/gate.md", add=[version_address(5)])
    guard reply is Ready(preview) else { fail(@debug.to_string(reply)) }
    assert_eq(
      case.app.save_milestone_mapping({
        change,
        expected_fingerprint: preview.fingerprint,
      }),
      Saved("kb/gate.md"),
    )
    case.refresh()
    assert_eq(counted(case.milestone("kb:/gate.md")), (1, 1, 0))
  })
}
