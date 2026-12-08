///|
fn pick_md(seed : UInt32, bound : Int32) -> Int32 {
  if bound <= 0 {
    0
  } else {
    (seed % bound.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
fn gen_markdown_doc(seed : UInt32) -> String {
  let blocks : Array[String] = []
  let has_fm = pick_md(seed, 2) == 0
  if has_fm {
    blocks.push("---\ntype: Guide\ntitle: \"Sample \{seed % 100U}\"\n---")
  }
  let count = pick_md(seed >> 2, 6) + 2
  for i in 0..<count {
    let s = seed ^ (i.reinterpret_as_uint() * 0x9e37_79b9U)
    match pick_md(s, 7) {
      0 => {
        let level = pick_md(s >> 3, 4) + 1
        let hashes = String::make(level, '#')
        blocks.push("\{hashes} Section \{i}")
      }
      1 => blocks.push("Paragraph text \{i} with café and 🌙 emoji.")
      2 =>
        blocks.push("> preface \{i}\n>\n> ## Quoted \{i}\n> quoted body \{i}")
      3 =>
        blocks.push(
          "- item \{i} first\n\n  ## In item \{i}\n\n  item \{i} tail\n- second item \{i}",
        )
      4 => blocks.push("| ColA | ColB |\n| --- | --- |\n| a\{i} | b\{i} |")
      5 => blocks.push("```text\n# Not a heading \{i}\ncode line\n```")
      _ => blocks.push("***")
    }
  }
  let sep = if pick_md(seed >> 11, 2) == 0 { "\r\n\r\n" } else { "\n\n" }
  let prefix = if pick_md(seed >> 12, 2) == 0 { "\u{FEFF}" } else { "" }
  prefix + blocks.join(sep) + "\n"
}

///|
test "law: MarkdownProvider produces deterministic nested outlines, sections start with headings, and comment ranges match part ranges" {
  let provider = @markdown.MarkdownProvider()
  @expect.for_all(
    (seed : UInt32) => {
      let raw = gen_markdown_doc(seed)
      let text = @text.document_text(raw)
      let o1 = provider.outline(text)
      let o2 = provider.outline(text)
      let all = o1.all_parts()
      @expect.expect_all(s => {
        // Determinism: two calls give equal outlines.
        s.expect(o1).to_equal(o2)
        for part in all {
          match part.selector() {
            TextSpan(range) => {
              s.expect(range.start() >= 0).to_equal(true)
              s.expect(range.end() <= text.length()).to_equal(true)
              // Nested inside every ancestor.
              for anc in o1.ancestors_of(part.key()) {
                if anc.selector() is TextSpan(ar) {
                  s.expect(range.start() >= ar.start()).to_equal(true)
                  s.expect(range.end() <= ar.end()).to_equal(true)
                }
              }
              // Section text starts with its heading (`#` marks) and contains its title.
              if part.kind() is Section(level~) {
                let slice = text.slice(range)
                let hashes = String::make(level, '#')
                s.expect(slice.has_prefix(hashes)).to_equal(true)
                if part.title() is Some(title) {
                  s.expect(slice.contains(title)).to_equal(true)
                }
              }
              // Comment range anchoring on a paragraph part recovers the exact part range.
              if part.kind() is Paragraph &&
                range.end() > range.start() &&
                range.end() - range.start() <= @text.max_exact_code_points {
                let selectors = @text.select(text, range)
                s
                .expect(@text.anchor(text, selectors))
                .to_equal(Anchored(range))
              }
            }
            Scheme(_, _) => s.expect(true).to_equal(false)
          }
        }
      })
    },
    seed=0x4300_0001UL,
    count=64U,
    max_size=32U,
  )
}
