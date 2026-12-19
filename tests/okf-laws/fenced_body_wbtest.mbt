///|
/// One opener per generated width. A shorter run inside a fence does
/// not start a new block or put code in the prose.
test "law: separating fenced blocks preserves each gap in source order" {
  let path = @okf.BundlePath("/guide.md")
  let store = @okf.StorePath("guide.md")
  @expect.for_all(
    (choices : Array[UInt32]) => {
      let text = StringBuilder()
      let expected : Array[String] = []
      let labels : Array[String] = []
      for i, choice in choices {
        let marker = if choice % 2U == 0U { "~" } else { "`" }
        let width = 3 + (choice / 2U % 10U).reinterpret_as_int()
        let fence = marker.repeat(width)
        let info = if choice % 3U == 0U { "" } else { "lang-\{i}" }
        let gap = if i == 0 { "Intro\n" } else { "\nGap \{i}\n" }
        expected.push(gap)
        labels.push(info)
        text.write_string(gap)
        text.write_string(
          fence + info + "\n" + marker.repeat(width - 1) + "\nhidden\n" + fence,
        )
      }
      text.write_string("\nEnd")
      expected.push("\nEnd")
      let body = @okf.Document(path, store, text.to_string()).fenced_body()
      @expect.expect_all(s => {
        s.expect(body.fences.iter().collect()).to_equal(labels)
        s.expect(body.segments.iter().collect()).to_equal(expected)
        s.expect(body.prose).to_equal(expected.join(""))
      })
    },
    count=80,
    max_size=12,
    max_shrinks=100,
    seed=2026,
  )
}
