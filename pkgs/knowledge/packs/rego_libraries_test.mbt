///|
fn read_libraries(text : String) -> @packs.PackLoad raise {
  @packs.PackLoad::read(@packs.PackOrigin("rules/sample.yaml"), text)
}

///|
fn library_pack(label : String) -> String {
  (
    #|pack: example
    #|rego-libraries:
    #|  - |
    #|    package lib.labels
    #|    label(s) := concat("", ["PREFIX", s])
    #|    sees_other if { data.lib.other.visible }
    #|  - |
    #|    package lib.other
    #|    visible := true
    #|rules:
    #|  - name: first
    #|    rego: |
    #|      package check
    #|      import data.lib.labels
    #|      import data.lib.labels as second
    #|      deny contains labels.label("first") if { second.label("") != "" }
    #|      deny contains "leak" if { labels.sees_other }
    #|  - name: second
    #|    rego:
    #|      rule: issue
    #|      module: |
    #|        package check
    #|        import data.lib.labels as l
    #|        import data.lib.other
    #|        issue contains l.label("second") if { l.sees_other }
  ).replace_all(old="PREFIX", new=label)
}

///|
test "checks link only their imported modules, including aliases, within one pack" {
  fn run(label : String) -> (@packs.RulePack, Array[String]) raise {
    let pack = @packs.RulePack(
      @packs.PackOrigin("rules/sample.yaml"),
      library_pack(label),
    )
    let kb = @okf.discover(
      @okf.DocumentSet::of_texts([
        ("index.md", "---\nokf_version: \"0.3\"\n---\n# Sample\n"),
        ("a.md", "---\ntype: Guide\n---\n# A\n"),
      ]),
    )
    let rules = pack.rules().iter().map(r => r.to_rule()).collect()
    let report = @knowledge.validate(
      kb,
      [@knowledge.RuleSet("example", rules)],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
    )
    (pack, report.findings().iter().map(f => f.message).collect())
  }
  let (a, first) = run("a")
  let (b, second) = run("b")
  @expect.expect_all(s => {
    s.expect(first).to_equal(["afirst", "asecond"])
    s.expect(second).to_equal(["bfirst", "bsecond"])
    s.expect(a.rules()[0].check() == b.rules()[0].check()).to_equal(false)
  })
}

///|
test "invalid library declarations and imports reject the pack" {
  let source = library_pack("a")
  for
    (old, replacement) in [
      ("package lib.other", "package lib.labels"),
      ("package lib.other", "package check"),
      ("package lib.other", "package lib.x.y"),
      ("package lib.other", "package lib.other\n    import data.lib.labels"),
      ("package check", "package lib.check"),
      ("import data.lib.other", "import data.lib.missing"),
      ("import data.lib.other", "import data[\"lib\"].missing"),
      ("import data.lib.other", "import data.lib.other.visible"),
      ("import data.lib.other", "import data.lib.other as input"),
      ("import data.lib.other", "import data.lib.other as data"),
    ] {
    let load = read_libraries(source.replace_all(old~, new=replacement))
    @expect.expect(load is Invalid(_, _)).to_equal(true)
  }
}

///|
test "duplicate library keys fail at the second key even without checks" {
  let result = read_libraries(
    "pack: example\nrego-libraries: []\nrego-libraries: []\n",
  )
  @expect.expect(
    result is Invalid(_, PackError(line=3, problem=InvalidYaml(_))),
  ).to_equal(true)
}

///|
test "unused library errors include the declaration line" {
  let load = read_libraries(
    (
      #|pack: bad
      #|rego-libraries:
      #|  - |
      #|    package lib.unused
      #|    bad := missing_function(true)
    ),
  )
  @expect.expect(
    load is Invalid(_, PackError(line=4, problem=InvalidRego("lib.unused", _))),
  ).to_equal(true)
}

///|
test "imports have stable source order and aliases link only one copy" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/sample.yaml"),
    library_pack("p"),
  )
  guard pack.rules()[0].check() is Rego(first) &&
    pack.rules()[1].check() is Rego(second) else {
    fail("expected two embedded checks")
  }
  @expect.expect(first.library_sources().length()).to_equal(1)
  @expect.expect(second.library_sources().length()).to_equal(2)
  @expect.expect_all(s => {
    s.expect(first.library_sources()[0]).to_equal(second.library_sources()[0])
    s
    .expect(second.library_sources()[1].has_prefix("package lib.other"))
    .to_equal(true)
    s.expect(first.source().has_prefix("package check")).to_equal(true)
  })
}

///|
test "a classifier cannot silently use an unlinked library" {
  let classifiers =
    #|classify:
    #|  - name: classify-label
    #|    rego: |
    #|      package classify
    #|      import data.lib.other
    #|      facts := [] if { other.visible }
  let result = read_libraries(library_pack("x") + "\n" + classifiers)
  @expect.expect(
    result
    is Invalid(_, PackError(problem=InvalidRego("classify-label", _), ..)),
  ).to_equal(true)
}

///|
test "a pack without the library key keeps ordinary Rego package names" {
  let source =
    #|pack: example
    #|rules:
    #|  - name: normal
    #|    rego: |
    #|      package lib.example
    #|      import data.lib.other
    #|      deny contains "example" if { other.visible }
  @expect.expect(read_libraries(source) is Loaded(_)).to_equal(true)
}

///|
test "linked source limit counts UTF-8 bytes per check and once per alias group" {
  // Two checks import labels. Only the second also imports other.
  let base = library_pack("é")
  let origin = @packs.PackOrigin("rules/sample.yaml")
  let pack = @packs.RulePack(origin, base)
  let mut bytes = 0
  for rule in pack.rules() {
    guard rule.check() is Rego(check) else { fail("expected Rego") }
    for source in check.library_sources() {
      bytes += @utf8.encode(source).length()
    }
  }
  let slack = @packs.admission_max_source_bytes.to_int() - bytes
  // Add an ASCII comment to each module. The duplicated one stays below
  // the ordinary source limit even when the linked total exceeds it.
  let half = slack / 3
  for extra in [-1, 0, 1] {
    let text = base
      .replace_all(
        old="package lib.labels",
        new="package lib.labels #" + "a".repeat(half - 2),
      )
      .replace_all(
        old="package lib.other",
        new="package lib.other #" + "a".repeat(slack - 2 * half - 2 + extra),
      )
    let result = read_libraries(text)
    if extra <= 0 {
      @expect.expect(result is Loaded(_)).to_equal(true)
    } else {
      @expect.expect(
        result is Invalid(_, PackError(problem=AdmissionRefused(_), ..)),
      ).to_equal(true)
    }
  }
}
