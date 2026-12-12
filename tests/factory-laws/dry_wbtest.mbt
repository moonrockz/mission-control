///|
test "law: order and repeated build targets preserve the bounded report" {
  @expect.for_all(
    (seed : UInt32) => {
      let debit = pick(seed, 101)
      let signature = pick(seed, 40)
      let rubric : Json = {
        "version": "trial",
        "body": 60,
        "signature": signature,
        "visibility": 30,
        "dependency": 30,
        "targets": 20,
        "compatible": 20,
        "debit": debit,
        "require_references": false,
      }
      let make = fn(index : Int32, targets : Array[String]) -> Json {
        {
          "side": "candidate",
          "repo": "r",
          "revision": "a",
          "path": "p\{index}.scala",
          "language": "scala3",
          "package_name": "demo",
          "targets": targets,
          "id": "urn:mc:res:01jf2m0000000000000000000\{index}",
          "text": "def f\{index}(x: Int): Int = x + 1\ndef g\{index}(y: Int): Int = y * 2",
        }
      }
      let assess = fn(files : Array[Json]) -> Json raise {
        let input : Json = { "format": 1, "files": files, "rubric": rubric }
        @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
      }
      let a = make(0, ["js", "jvm", "native"])
      let b = make(1, ["native", "jvm", "js"])
      let first = assess([a, b])
      let second = assess([b, make(0, ["jvm", "js", "native", "js"])])
      @expect.expect(first).to_equal(second)
      guard first
        is {
          "findings": [{ "match_confidence": Number(points, ..), .. }, _],
          "change_score": Number(score, ..),
          ..
        } else {
        fail(first.stringify())
      }
      @expect.expect(score).to_equal((100 - debit * 2).max(0).to_double())
      @expect.expect(points).to_equal((60 + signature).to_double())
    },
    seed=0x18423UL,
    count=48U,
    max_size=64U,
  )
}
