///|
test "law: changing the source changes provenance but preserves content" {
  @expect.for_all(
    (seed : Seeds) => {
      let bundle = generated_release(seed.a, seed.b)
      let id = bundle.manifest.id.text()
      let hash = bundle.digest.text()
      let commit = "a".repeat(40)
      let checksum = "1".repeat(64)
      let file = "pkg-\{seed.c}.jar"
      let git =
        $|{"Git":{"location":"publisher","commit":"\{commit}"}}
      let maven =
        $|{"Maven":{"location":"\{file}","sha256":"\{checksum}"}}
      for
        (source, origin) in [
          (git, "Git publisher commit=\{commit} directory=rules"),
          (maven, "Maven \{file} sha256=\{checksum} directory=rules"),
          ("\"Directory\"", "rules"),
        ] {
        let doc =
          $|{"format":2,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"rules","sha256":"\{hash}","source":\{source}}]}
        let selection = @standards.Selection(doc)
        guard selection.resolve([bundle]) is Complete(graph) else {
          fail("expected the same release")
        }
        let encoded = graph.encode()
        let lock = @standards.Lock(encoded)
        let node = lock.nodes[0]
        node.check(bundle)
        if node.pin.source is Package(_) {
          let changed = generated_release(seed.a, seed.b ^ 1U)
          let revised = doc
            .replace(old=hash, new=changed.digest.text())
            .replace(old=checksum, new="2".repeat(64))
          guard @standards.Selection(revised).resolve([changed])
            is Complete(next) else {
            fail("the new selection should resolve on its own")
          }
          @expect.expect_call(() => lock.check_update(next)).to_raise(
            containing="changed content for the same release",
          )
        }
        @expect.expect_all(e => {
          e.expect(node.pin.origin()).to_equal(origin)
          e.expect(node.pin.digest.text()).to_equal(hash)
          if node.pin.source is Directory {
            e.expect(encoded.contains("\"source\"")).to_be_false()
            e.expect(encoded.contains("\"format\":1")).to_be_true()
          } else {
            e.expect(encoded.contains(source)).to_be_true()
            e.expect(encoded.contains("\"format\":2")).to_be_true()
          }
        })
      }
    },
    count=32U,
    seed=0x1840401UL,
    max_size=20U,
  )
}
