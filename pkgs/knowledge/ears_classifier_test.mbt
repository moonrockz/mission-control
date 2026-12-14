///|
test "classify_ears_range emits sentence patterns, problems, roles, and part summary" {
  let doc = @text.document_text(
    "WHEN a score is below the floor, the gate SHALL fail. Score floors are good.",
  )
  let part = @view.PartKey("0")
  let range = @text.TextRange(start=0, end=doc.length())
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let facts = @knowledge.classify_ears_range(doc, part, range, dialects[:])
  let patterns : Array[(String, String)] = []
  let problems : Array[(String, String)] = []
  let roles : Array[(String, String)] = []
  let mut part_pattern : String? = None
  for f in facts {
    match (f.target(), f.key().as_str(), f.value()) {
      (Within(_, r), "ears-pattern", v) => patterns.push((doc.slice(r), v))
      (Within(_, r), "ears-problem", v) => problems.push((doc.slice(r), v))
      (Within(_, r), "ears-role", v) => roles.push((doc.slice(r), v))
      (Part(k), "ears-pattern", v) if k == part => part_pattern = Some(v)
      _ => ()
    }
  }
  @expect.expect_all(check => {
    check
    .expect(patterns)
    .to_equal([
      ("WHEN a score is below the floor, the gate SHALL fail.", "event-driven"),
    ])
    check
    .expect(problems)
    .to_equal([("Score floors are good.", "expected-system")])
    check
    .expect(roles)
    .to_equal([
      ("WHEN a score is below the floor", "trigger"),
      ("the gate", "system"),
      ("SHALL", "modal"),
      ("fail.", "response"),
    ])
    check.expect(part_pattern).to_equal(Some("event-driven"))
  })
}

///|
test "classify_ears_range reports missing-shall and omits part summary when no sentence parses" {
  let doc = @text.document_text("The gate is ready.")
  let part = @view.PartKey("0")
  let range = @text.TextRange(start=0, end=doc.length())
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let facts = @knowledge.classify_ears_range(doc, part, range, dialects[:])
  let problems : Array[(String, String)] = []
  let mut has_part_pattern = false
  for f in facts {
    match (f.target(), f.key().as_str(), f.value()) {
      (Within(_, r), "ears-problem", v) => problems.push((doc.slice(r), v))
      (Part(_), "ears-pattern", _) => has_part_pattern = true
      _ => ()
    }
  }
  @expect.expect_all(check => {
    check.expect(problems).to_equal([("The gate is ready.", "missing-shall")])
    check.expect(has_part_pattern).to_be_false()
  })
}

///|
test "classify_ears_range maps emphasis marks back to source coordinates" {
  let doc = @text.document_text(
    "**WHEN** a score is below the floor, the gate SHALL fail.",
  )
  let part = @view.PartKey("0")
  let range = @text.TextRange(start=0, end=doc.length())
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let facts = @knowledge.classify_ears_range(doc, part, range, dialects[:])
  let roles : Array[(String, String)] = []
  for f in facts {
    if f.target() is Within(_, r) && f.key().as_str() == "ears-role" {
      roles.push((doc.slice(r), f.value()))
    }
  }
  @expect.expect(roles).to_equal([
    ("**WHEN** a score is below the floor", "trigger"),
    ("the gate", "system"),
    ("SHALL", "modal"),
    ("fail.", "response"),
  ])
}

///|
test "classify_ears_range summary prefers complex then first non-ubiquitous then ubiquitous" {
  let part = @view.PartKey("0")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let get_summary = (s : String) => {
    let doc = @text.document_text(s)
    let facts = @knowledge.classify_ears_range(
      doc,
      part,
      @text.TextRange(start=0, end=doc.length()),
      dialects[:],
    )
    let mut found : String? = None
    for f in facts {
      if f.target() == @view.Target::Part(part) &&
        f.key().as_str() == "ears-pattern" {
        found = Some(f.value())
      }
    }
    found
  }
  @expect.expect_all(check => {
    check
    .expect(
      get_summary(
        "The gate SHALL keep a log. WHEN a score is below the floor, the gate SHALL fail.",
      ),
    )
    .to_equal(Some("event-driven"))
    check
    .expect(
      get_summary(
        "WHEN a score is below the floor, the gate SHALL fail. WHILE armed, WHEN a button is pressed, the gate SHALL fire.",
      ),
    )
    .to_equal(Some("complex"))
    check
    .expect(get_summary("The gate SHALL keep a log."))
    .to_equal(Some("ubiquitous"))
  })
}

///|
test "classify_ears_range uses caller lexicon dialects" {
  let doc = @text.document_text("Mission Control SHALL publish one version.")
  let part = @view.PartKey("0")
  let range = @text.TextRange(start=0, end=doc.length())
  let lexicon = @ears.Lexicon::from_yaml("systems:\n  - Mission Control\n")
  let with_lex : Array[&@ears.Dialect] = [@ears.openspec_dialect(), lexicon]
  let without_lex : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let facts_with = @knowledge.classify_ears_range(doc, part, range, with_lex[:])
  let facts_without = @knowledge.classify_ears_range(
    doc,
    part,
    range,
    without_lex[:],
  )
  let mut got_with : String? = None
  for f in facts_with {
    if f.target() is Within(_, _) && f.key().as_str() == "ears-pattern" {
      got_with = Some(f.value())
    }
  }
  let mut got_without : String? = None
  for f in facts_without {
    if f.target() is Within(_, _) && f.key().as_str() == "ears-problem" {
      got_without = Some(f.value())
    }
  }
  @expect.expect_all(check => {
    check.expect(got_with).to_equal(Some("ubiquitous"))
    check.expect(got_without).to_equal(Some("expected-system"))
  })
}
