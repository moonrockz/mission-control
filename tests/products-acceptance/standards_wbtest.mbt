///|
async test "locked vocabulary on the host file system" {
  run_products_feature("standards.feature")
}

///|
async test "the dictionary reports the locked package after the source is gone" {
  with_workspace(ws => {
    write_text(
      ws.mount_dir,
      "selection.json",
      @sample.governance_selection(@sample.jar_pin),
    )
    let jar = ws.mount_dir.join_tree(@app.TreePath("rules.jar")).to_string()
    @fs.write_file(
      jar,
      @fs.read_file("tools-bundle-acceptance/fixtures/rules.jar").binary(),
    )
    let repo = @extension.RepositoryPath(ws.root.to_string())
    let origin = @extension.RepositoryPath(ws.mount_dir.to_string())
    ignore(@host.standards(repo, Install(Some(origin))))
    @fs.remove(jar)
    let dict = inspect_dictionary_on(ws)
    guard dict.concepts
      .iter()
      .find_first(t => {
        t.iri == "https://moonrockz.github.io/standards/governance#reviewer"
      })
      is Some(term) else {
      fail("missing packaged reviewer: \{@debug.to_string(dict.problems)}")
    }
    @expect.expect_all(e => {
      e.expect(dict.problems.length()).to_equal(0)
      e
      .expect(term.graph_name)
      .to_equal(
        "\{@sample.governance_id} from Maven rules.jar sha256=\{@sample.jar_digest} directory=\{@sample.jar_root}",
      )
      e.expect(term.access is ReadOnly).to_be_true()
    })
  })
}

///|
async fn install_vocabulary(ws : WorkspaceFixture, version : String) -> Unit {
  let example = @sample.example(version)
  write_text(ws.mount_dir, "selection.json", example.selection)
  for file in example.snapshot.files {
    write_text(
      ws.mount_dir,
      "policy/" + file.path.text(),
      @utf8.decode(file.bytes),
    )
  }
  let repo = @extension.RepositoryPath(ws.root.to_string())
  let source = @extension.RepositoryPath(ws.mount_dir.to_string())
  ignore(
    @host.standards(
      repo,
      if version == "1.0.0" {
        Install(Some(source))
      } else {
        Update(source)
      },
    ),
  )
}

///|
async fn check_mapping(ws : WorkspaceFixture, version : String) -> Unit {
  let dict = inspect_dictionary_on(ws)
  let local_terms = ws.root.join_tree(
    @app.TreePath(".mission-control/dictionary/local.ttl"),
  )
  let contents = @fs.read_file(local_terms.to_string()).text()
  let shared = dict.concepts.iter().find_first(t => t.iri == @sample.reviewer)
  guard shared is Some(term) else {
    fail("missing reviewer: \{@debug.to_string(dict.problems)}")
  }
  @expect.expect_all(e => {
    e.expect(contents).to_equal(@sample.local_terms)
    e.expect(dict.problems.length()).to_equal(0)
    e.expect(term.graph_name).to_equal("team/policy@\{version} from policy")
    e.expect(term.access is ReadOnly).to_be_true()
    e
    .expect(
      dict.concepts
      .iter()
      .any(t => {
        t.iri == "urn:local:reviewer" &&
        t.access is ReadWrite &&
        t.related.contains(@sample.reviewer)
      }),
    )
    .to_be_true()
    e.expect(dict.concepts.iter().any(t => t.iri == "urn:guide")).to_be_false()
    for name in ["Capability", "SourceCode"] {
      e
      .expect(
        dict.concepts
        .iter()
        .any(t => t.iri == "urn:mc:vocab#" + name && t.kind is Class),
      )
      .to_be_true()
    }
  })
}
