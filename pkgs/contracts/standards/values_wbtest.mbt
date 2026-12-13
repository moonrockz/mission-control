///|
test "portable path and exact release boundaries" {
  for
    name in [
      "",
      "../x",
      "a\\b",
      "/a",
      ".git",
      "aux.txt",
      "a/.local",
      "Ä",
      "a.".repeat(97),
      "a/".repeat(12) + "x",
    ] {
    @expect.expect_call(() => ignore(Path(name))).to_raise()
  }
  for
    name in [
      "team/x@1",
      "team/x@1.00.3",
      "team/x@1.*.0",
      "team/x@1.0.0-beta",
      "x@1.0.0",
      "a/B@1.0.0",
      "a".repeat(121) + "/b@0.0.0",
    ] {
    @expect.expect_call(() => ignore(Release(name))).to_raise()
  }
  let leaf = "a".repeat(192)
  let deep = "a/".repeat(11) + "x"
  let wide = "a".repeat(120) + "/b@0.0.0"
  @expect.expect_all(e => {
    e.expect(Path(leaf).text()).to_equal(leaf)
    e.expect(Path(deep).text()).to_equal(deep)
    e.expect(Release(wide).text()).to_equal(wide)
  })
}

///|
test "one spellings table rejects file, directory and case aliases" {
  for
    pair in [
      ("a", "a"),
      ("a", "a/b"),
      ("a/b", "A"),
      ("a/b", "A/c"),
      ("Name", "name"),
    ] {
    let first : File = { path: Path(pair.0), bytes: b"", }
    let second : File = { path: Path(pair.1), bytes: b"", }
    @expect.expect_call(() => ignore(content_digest([first, second]))).to_raise(
      containing="collision",
    )
  }
}

///|
test "wire inputs reject duplicate keys and unknown features or fields" {
  let manifest =
    #|{"format":1,"id":"org/vocab@1.0.0","requires":[],"dependencies":[],"exports":{}}
  ignore(Manifest(manifest))
  for
    bad in [
      manifest.replace(old="\"format\":1", new="\"format\":2"),
      manifest.replace(old="\"format\":1", new="\"format\":1,\"format\":1"),
      manifest.replace(old="\"format\":1", new="\"format\":1,\"run\":true"),
      manifest.replace(old="\"requires\":[]", new="\"requires\":[\"other\"]"),
      manifest.replace(old="{}", new="{\"standards.json\":\"Skill\"}"),
      manifest.replace(old="{}", new="{\"file\":\"Unknown\"}"),
      manifest.replace(old="{}", new="{\"file\":\"Vocabulary\"}"),
    ] {
    @expect.expect_call(() => ignore(Manifest(bad))).to_raise()
  }
  ignore(Manifest(manifest + " ".repeat(65536 - manifest.length())))
  @expect.expect_call(() => {
    ignore(Manifest(manifest + " ".repeat(65537 - manifest.length())))
  }).to_raise()
}

///|
test "a graph of maximum size escaped manifests fits in the lock" {
  let roots = []
  let snapshots = []
  let sources = []
  for i in 0..<max_nodes {
    let id = "team/group\{i}@1.0.0"
    let contents =
      $|{"format":1,"id":"\{id}","requires":[],"dependencies":[],"exports":{}}
    let raw = contents + "\n".repeat(max_manifest_bytes - contents.length())
    let snapshot = Snapshot([
      { path: Path("standards.json"), bytes: @utf8.encode(raw), },
    ])
    roots.push(id)
    snapshots.push(snapshot)
    sources.push(SourceWire::{
      id,
      directory: "g\{i}",
      source: None,
      sha256: snapshot.digest.text(),
    })
  }
  let wire : SelectionWire = { format: 1, roots, sources, }
  let selection = Selection(ToJson::to_json(wire).stringify())
  guard selection.resolve(ReadOnlyArray::from_array(snapshots))
    is Complete(graph) else {
    fail("expected a complete graph")
  }
  let encoded = graph.encode()
  let lock = Lock(encoded)
  @expect.expect_all(e => {
    e.expect(lock.nodes.length()).to_equal(max_nodes)
    e.expect(encoded.length() > 8 * 1024 * 1024).to_be_true()
  })
}
