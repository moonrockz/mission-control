///|
test "law: source observations use normalized code points across line ends" {
  @expect.for_all(
    (seed : UInt32) => {
      let n = (seed % 32U).reinterpret_as_int()
      let value : Json = {
        "format": 1,
        "files": [
          {
            "side": "candidate",
            "repo": "demo",
            "revision": "b",
            "path": "a.mbt",
            "id": "urn:mc:res:01jf2m00000000000000000000",
            "language": "moonbit",
            "package_name": "p",
            "targets": ["js"],
            "text": "🛰\r\n".repeat(n) + "use",
          },
        ],
      }
      let source = @analysis.Collection::parse(@utf8.encode(value.stringify())).sources[0]
      let selected = source.range(2 * n, 2 * n + 3)
      @expect.expect(source.document.slice(selected)).to_equal("use")
    },
    seed=0x184UL,
    count=48U,
    max_size=64U,
  )
}
