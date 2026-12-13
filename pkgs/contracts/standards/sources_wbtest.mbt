///|
test "commit, tag and HTTPS location boundaries" {
  for commit in ["a".repeat(39), "A".repeat(40), "1".repeat(41)] {
    @expect.expect_call(() => ignore(GitCommit(commit))).to_raise()
  }
  for tag in ["", "v".repeat(129), "v//tag", "v/.draft", "bad.lock"] {
    @expect.expect_call(() => ignore(GitTag(tag))).to_raise()
  }
  let address = "https://a/" + "a".repeat(1014)
  for
    url in [
      address + "x",
      "https://a/b?q",
      "https://host/file#part",
      "https://a/../b",
    ] {
    @expect.expect_call(() => ignore(ArtifactUrl(url))).to_raise()
  }
  let commit = GitCommit("a".repeat(40))
  let tag = GitTag("v".repeat(128))
  let url = ArtifactUrl(address)
  @expect.expect_all(e => {
    e.expect(commit.text().length()).to_equal(40)
    e.expect(tag.text().length()).to_equal(128)
    e.expect(url.text().length()).to_equal(1024)
  })
}

///|
test "the original directory lock still encodes byte for byte" {
  let manifest =
    $|{"format":1,"id":"team/test@1.0.0","requires":[],"dependencies":[],"exports":{}}
  let release = Snapshot([
    { path: Path("standards.json"), bytes: @utf8.encode(manifest), },
  ])
  let digest = release.digest.text()
  let doc =
    $|{"format":1,"roots":["team/test@1.0.0"],"sources":[{"id":"team/test@1.0.0","directory":"inside","sha256":"\{digest}"}]}
  let expected =
    $|{"format":1,"roots":["team/test@1.0.0"],"nodes":[{"directory":"inside","sha256":"\{digest}","manifest":\{Json::string(manifest).stringify()},"hashes":[]}]}
  guard Selection(doc).resolve([release]) is Complete(graph) else {
    fail("missing directory")
  }
  @expect.expect(graph.encode()).to_equal(expected)
  @expect.expect(Lock(expected).nodes[0].pin.origin()).to_equal("inside")
}

///|
fn approved_source(source : String, format~ : Int32 = 2) -> Selection raise {
  let hash = "b".repeat(64)
  let text =
    $|{"format":\{format},"roots":["team/test@1.0.0"],"sources":[{"id":"team/test@1.0.0","directory":"inside","sha256":"\{hash}","source":\{source}}]}
  Selection(text)
}

///|
test "source approvals are explicit and separate from content" {
  let revision = "a".repeat(40)
  let digest = "d".repeat(64)
  let git =
    $|{"Git":{"location":"repo","commit":"\{revision}","tag":"v1.2.3"}}
  let jar =
    $|{"Maven":{"location":"team.jar","sha256":"\{digest}"}}
  for source in [git, jar, "\"Directory\""] {
    guard approved_source(source).resolve([]) is Need(pin) else {
      fail("missing approval")
    }
    @expect.expect(pin.digest.text()).to_equal("b".repeat(64))
    @expect.expect_call(() => ignore(approved_source(source, format=1))).to_raise()
  }
}

///|
test "a selection rejects ambiguous, unsafe or incomplete sources" {
  let sha = "1".repeat(64)
  let bad = [
    "null",
    "{}",
    "\"Unknown\"",
    (
      $|{"Zip":{"location":"data.zip","sha256":"foo"}}
    ),
    (
      $|{"Zip":{"location":"../data.zip","sha256":"\{sha}"}}
    ),
    (
      $|{"Maven":{"location":"file.zip","sha256":"\{sha}"}}
    ),
    (
      $|{"GitHub":{"location":"https://github.com/team/name/archive/data.zip","sha256":"\{sha}"}}
    ),
    (
      $|{"Npm":{"location":"http://registry.test/a.tgz","sha256":"\{sha}"}}
    ),
    (
      $|{"Npm":{"location":"https://user@registry.test/a.tgz","sha256":"\{sha}"}}
    ),
    (
      $|{"Git":{"location":"repo","commit":"main"}}
    ),
    (
      $|{"Git":{"location":"repo","commit":"\{"f".repeat(40)}","tag":"../x"}}
    ),
    (
      $|{"Zip":{"location":"data.zip","sha256":"\{sha}","extra":true}}
    ),
  ]
  for text in bad {
    @expect.expect_call(() => ignore(approved_source(text))).to_raise()
  }
}
