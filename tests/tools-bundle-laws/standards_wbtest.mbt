///|
fn export_file(name : String, bytes : Bytes) -> @standards.File raise {
  { path: @standards.Path(name), bytes, }
}

///|
test "law: digest is independent of listing order and binds each path and byte" {
  @expect.for_all(
    (s : Seeds) => {
      let key = "rules/\{s.a}.json"
      let content = @utf8.encode("π\{s.b}\r\n")
      let first = export_file(key, content)
      let second = export_file("guide.md", @utf8.encode(s.c.to_string()))
      let original = @standards.content_digest([first, second])
      let reversed = @standards.content_digest([second, first])
      let renamed = @standards.content_digest([
        export_file(key + "x", content),
        second,
      ])
      let edited = @standards.content_digest([
        export_file(key, content + b"x"),
        second,
      ])
      @expect.expect_all(e => {
        e.expect(original.text()).to_equal(reversed.text())
        e.expect(original != renamed).to_be_true()
        e.expect(original != edited).to_be_true()
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1840001UL,
  )
}

///|
test "law: a portable digest uses byte lengths and big-endian framing" {
  let digest = @standards.content_digest([export_file("a", b"bc")])
  let other = @standards.content_digest([export_file("ab", b"c")])
  @expect.expect_all(e => {
    e
    .expect(digest.text())
    .to_equal(
      "b534ce16ac9c8b36823f39a395ce8e0e3c7ad9605b82b5444f18cadacd217a5d",
    )
    e.expect(digest != other).to_be_true()
  })
}

///|
fn generated_release(
  version : UInt32,
  payload : UInt32,
) -> @standards.Snapshot raise {
  let id = "team/shared@1.0.\{version % 999999999U}"
  let manifest =
    $|{"format":1,"id":"\{id}","requires":[],"dependencies":[],"exports":{"terms.ttl":"Vocabulary"}}
  @standards.Snapshot([
    export_file("standards.json", @utf8.encode(manifest)),
    export_file("terms.ttl", @utf8.encode("# \{payload}\n")),
  ])
}

///|
test "law: only a checked release can round trip through the lock" {
  @expect.for_all(
    (s : Seeds) => {
      let snapshot = generated_release(s.a, s.b)
      let id = snapshot.manifest.id.text()
      let text =
        $|{"format":1,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"shared","sha256":"\{snapshot.digest.text()}"}]}
      let selection = @standards.Selection(text)
      guard selection.resolve([]) is Need(pin) else { fail("source required") }
      guard selection.resolve([snapshot]) is Complete(graph) else {
        fail("source already supplied")
      }
      let lock = @standards.Lock(graph.encode())
      let node = lock.nodes[0]
      node.check(snapshot)
      let other = generated_release(s.a, s.b ^ 1U)
      let rejected = try {
        node.check(other)
        false
      } catch {
        _ => true
      }
      @expect.expect_all(e => {
        e.expect(pin.id.text()).to_equal(id)
        e.expect(node.pin.digest.text()).to_equal(snapshot.digest.text())
        e.expect(rejected).to_be_true()
      })
    },
    count=48U,
    max_size=20U,
    seed=0x1840002UL,
  )
}
