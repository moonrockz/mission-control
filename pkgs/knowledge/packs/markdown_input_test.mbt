///|
fn fenced(text : String) -> @okf.FencedBody raise {
  @okf.Document(@okf.BundlePath("/a.md"), @okf.StorePath("a.md"), text).fenced_body()
}

///|
test "Markdown segments preserve boundaries and source order" {
  let sample = fenced(
    "---\ntype: Guide\n---\n🌒\r\n  ```Mermaid attrs\r\nA --> B\r\n  ```\r\n~~~\r\n~~~\r\nend",
  )
  @expect.expect_all(s => {
    s.expect(sample.prose).to_equal("🌒\n\n\nend")
    s
    .expect(sample.segments.iter().collect())
    .to_equal(["🌒\n", "\n", "\nend"])
    s.expect(sample.fences.iter().collect()).to_equal(["Mermaid attrs", ""])
  })
}

///|
test "unclosed fences ending on blank lines keep examples out of prose" {
  for eol in ["\n", "\r\n"] {
    let sample = fenced("🌒" + eol + "~~~sh" + eol + "![](foo)" + eol + eol)
    @expect.expect_all(s => {
      s.expect(sample.prose).to_equal("🌒\n\n")
      s.expect(sample.fences.iter().collect()).to_equal(["sh"])
    })
  }
}

///|
test "long nested fences, empty segments and unclosed blocks" {
  let long = fenced("```````md\n``````\n# hidden\n```````")
  let open = fenced("before\n~~~sh\n# hidden")
  let plain = fenced("### Actual\r\n\n    indented code\n")
  @expect.expect_all(s => {
    s.expect(long.segments.iter().collect()).to_equal(["", ""])
    s.expect(long.fences.iter().collect()).to_equal(["md"])
    s.expect(open.prose).to_equal("before\n")
    s.expect(plain.prose).to_equal("### Actual\n\n    indented code\n")
    s.expect(plain.fences.length()).to_equal(0)
  })
}

///|
test "embedded Markdown is opt-in, scoped to the selected document and fresh on revalidation" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/test.yaml"),
    (
      #|pack: markdown
      #|rules:
      #|  - name: with-markdown
      #|    select: { type: Guide }
      #|    rego:
      #|      markdown: true
      #|      module: |
      #|        package check
      #|        deny contains msg if {
      #|          input.document.markdown.fences == ["sh"]
      #|          contains(input.document.body, "secret")
      #|          not contains(input.document.markdown.prose, "secret")
      #|          input.document.markdown.prose == concat("", input.document.markdown.prose_segments)
      #|          msg := trim_space(input.document.markdown.prose)
      #|        }
      #|        deny contains "leaked to collection" if {
      #|          some d in input.documents
      #|          d.markdown
      #|        }
      #|  - name: no-markdown
      #|    select: { type: Guide }
      #|    rego: |
      #|      package check
      #|      deny contains "unexpected" if { input.document.markdown }
    ),
  )
  let rules = pack.rules().iter().map(r => r.to_rule()).collect()
  let sets = [@knowledge.RuleSet("checks", rules)]
  fn messages(text : String) -> Array[String] raise {
    let kb = @okf.discover(
      @okf.DocumentSet::of_texts([
        ("index.md", "---\nokf_version: \"0.3\"\n---\n# Index\n"),
        (
          "guide.md",
          "---\ntype: Guide\n---\n" + text + "\n```sh\nsecret\n```\n",
        ),
      ]),
    )
    let report = @knowledge.validate(
      kb,
      sets[:],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
    )
    report.findings().iter().map(f => f.message).collect()
  }
  let first = messages("first")
  let second = messages("second")
  @expect.expect_all(s => {
    s.expect(first).to_equal(["first"])
    s.expect(second).to_equal(["second"])
  })
}

///|
test "embedded Markdown requires an explicit boolean" {
  let result = @packs.PackLoad::read(
    @packs.PackOrigin("bad.yaml"),
    (
      #|pack: bad
      #|rules:
      #|  - name: bad-markdown
      #|    rego:
      #|      markdown: "true"
      #|      module: |
      #|        package check
      #|        deny := false
    ),
  )
  @expect.expect(
    result is Invalid(_, PackError(problem=WrongShape("markdown", _), ..)),
  ).to_equal(true)
}

///|
test "rules share one analysis in a validation and release it between runs" {
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Index\n"),
    ]),
  )
  let bodies : Array[@okf.FencedBody] = []
  let check = (ctx : @knowledge.ValidationContext) => {
    for pair in ctx.knowledge.documents() {
      bodies.push(ctx.fenced_body(pair.0, pair.1))
    }
    []
  }
  let rules = [
    @knowledge.RuleSet("sample", [
      @knowledge.Rule(@knowledge.RuleName("first"), Warning, check),
      @knowledge.Rule(@knowledge.RuleName("second"), Warning, check),
    ]),
  ]
  for _ in 0..<2 {
    @knowledge.validate(
      kb,
      rules[:],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
    )
    |> ignore
  }
  @expect.expect(bodies.length()).to_equal(4)
  @expect.expect_all(s => {
    s.expect(physical_equal(bodies[0], bodies[1])).to_equal(true)
    s.expect(physical_equal(bodies[1], bodies[2])).to_equal(false)
    s.expect(physical_equal(bodies[2], bodies[3])).to_equal(true)
  })
}

///|
test "math fences and an opener at EOF keep code and info out of prose" {
  let sample = fenced("```math\n# hidden\n```\n~~~shell")
  @expect.expect_all(s => {
    s.expect(sample.prose).to_equal("\n")
    s.expect(sample.fences.iter().collect()).to_equal(["math", "shell"])
  })
}

///|
test "the same bundle label and path cannot reuse another document's prose" {
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Index\n"),
    ]),
  )
  let other = @okf.Document(
    @okf.BundlePath("/index.md"),
    @okf.StorePath("index.md"),
    "Replacement",
  )
  let observed : Array[String] = []
  let check = @knowledge.Rule(@knowledge.RuleName("collision"), Warning, ctx => {
    for pair in ctx.knowledge.documents() {
      observed.push(ctx.fenced_body(pair.0, pair.1).prose)
      observed.push(ctx.fenced_body(pair.0, other).prose)
    }
    []
  })
  @knowledge.validate(
    kb,
    [@knowledge.RuleSet("sample", [check])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  |> ignore
  @expect.expect(observed).to_equal(["# Index\n", "Replacement"])
}
