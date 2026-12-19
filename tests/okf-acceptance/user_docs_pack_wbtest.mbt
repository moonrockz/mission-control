///|
fn load_user_docs_plan() -> @packs.RulePlan raise {
  let yaml = @fs.read_file_to_string("../rules/user-docs.yaml")
  let load = @packs.PackLoad::read(
    @packs.PackOrigin("rules/user-docs.yaml"),
    yaml,
  )
  guard !(load is Invalid(_, _)) else {
    fail("rules/user-docs.yaml failed to parse")
  }
  @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @packs.PolicyLayer(sources=[PackSource(load)]),
    [],
  )
}

///|
fn score_text(outcome : @scoring.Outcome) -> (String, @scoring.Grade)? {
  match outcome {
    Scored(score, grade) => Some((score.to_string(), grade))
    Unscored => None
  }
}

///|
fn score_bundle_docs(
  plan : @packs.RulePlan,
  kb : @okf.Knowledge,
) -> (@knowledge.Report, Map[String, @scoring.Scorecard], @scoring.Scorecard) raise {
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let validated = plan.validate_with_selections(kb, clock)
  let report = validated.report()
  let bundle = kb.bundles()[0]
  let cards : Map[String, @scoring.Scorecard] = Map([])
  let members : Array[@scoring.Scorecard] = []
  for doc in bundle.documents() {
    if !doc.is_concept() {
      continue
    }
    let view = plan.view_of(bundle, doc).view()
    let text = @text.document_text(doc.text())
    let key = @okf.DocKey::of(bundle, doc)
    let doc_findings = report
      .findings()
      .iter()
      .filter(f => {
        match f.subject {
          InBundle(lbl, p) => lbl == key.bundle && p == key.path
          _ => true
        }
      })
      .collect()
    let card = @scoring.score_resource(
      plan,
      view,
      text,
      doc_findings[:],
      validated.selections_for(key)[:],
    )
    cards[doc.path().to_string()] = card
    members.push(card)
  }
  let rubric = @scoring.Rubric::of_plan(plan)
  let container = @scoring.ContainerRef(id="urn:mc:docs:fixture", label="docs")
  let container_card = @scoring.score_container(
    rubric,
    container,
    members[:],
    [],
    [],
  )
  (report, cards, container_card)
}

///|
test "user-docs pack scores clean OKF and summary guides as grade A with zero unknown keys" {
  let plan = load_user_docs_plan()
  let kb = @okf.discover(load_fixture("../rules/fixtures/user-docs/clean"))
  let (report, cards, container) = score_bundle_docs(plan, kb)
  let unknown_keys = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "frontmatter-unknown-key")
    .collect()
  let guide = cards.get("/guide.md").unwrap()
  let site_guide = cards.get("/site-guide.md").unwrap()
  @expect.expect_all(s => {
    s.expect(unknown_keys.length(), label="frontmatter-unknown-key").to_equal(0)
    s
    .expect(score_text(guide.outcome), label="guide score")
    .to_equal(Some(("100", @scoring.Grade::A)))
    s.expect(guide.rule_problems.length()).to_equal(0)
    s
    .expect(score_text(site_guide.outcome), label="site-guide score")
    .to_equal(Some(("100", @scoring.Grade::A)))
    s.expect(site_guide.rule_problems.length()).to_equal(0)
    s
    .expect(score_text(container.outcome), label="container score")
    .to_equal(Some(("100", @scoring.Grade::A)))
  })
}

///|
test "user-docs pack scores wall-of-text draft with all four readability findings" {
  let plan = load_user_docs_plan()
  let kb = @okf.discover(
    load_fixture("../rules/fixtures/user-docs/wall-of-text"),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let rules = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string().has_prefix("user-docs-"))
    .map(f => f.rule.to_string())
    .collect()
  let dense = cards.get("/dense.md").unwrap()
  let heavy = cards.get("/heavy-guide.md").unwrap()
  let moderate = cards.get("/moderate-pacing.md").unwrap()
  let heavy_rules = report
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string().has_prefix("user-docs-") &&
      (match f.subject {
        InBundle(_, p) => p.to_string() == "/heavy-guide.md"
        _ => false
      })
    })
    .map(f => f.rule.to_string())
    .collect()
  let moderate_rules = report
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string().has_prefix("user-docs-") &&
      (match f.subject {
        InBundle(_, p) => p.to_string() == "/moderate-pacing.md"
        _ => false
      })
    })
    .map(f => f.rule.to_string())
    .collect()
  @expect.expect_all(s => {
    s.expect(rules.contains("user-docs-missing-sections")).to_equal(true)
    s.expect(rules.contains("user-docs-long-paragraph")).to_equal(true)
    s.expect(rules.contains("user-docs-unbroken-prose-run")).to_equal(true)
    s.expect(rules.contains("user-docs-low-visual-variety")).to_equal(true)
    s
    .expect(score_text(dense.outcome), label="dense score")
    .to_equal(Some(("62", @scoring.Grade::D)))
    s.expect(dense.rule_problems.length()).to_equal(0)
    s
    .expect(
      heavy_rules.contains("user-docs-prose-run-moderate"),
      label="heavy prose-run-moderate",
    )
    .to_equal(true)
    s
    .expect(
      heavy_rules.contains("user-docs-long-list-item"),
      label="heavy long-list-item",
    )
    .to_equal(true)
    s
    .expect(
      heavy_rules.contains("user-docs-dense-list-run"),
      label="heavy dense-list-run",
    )
    .to_equal(true)
    s
    .expect(
      heavy_rules.contains("user-docs-visual-pacing-heavy"),
      label="heavy visual-pacing-heavy",
    )
    .to_equal(true)
    s
    .expect(
      heavy_rules.contains("user-docs-visual-pacing-moderate"),
      label="heavy does not double-count moderate pacing",
    )
    .to_equal(false)
    s
    .expect(score_text(heavy.outcome), label="heavy-guide score")
    .to_equal(Some(("76", @scoring.Grade::C)))
    s.expect(heavy.rule_problems.length()).to_equal(0)
    s
    .expect(
      moderate_rules.contains("user-docs-visual-pacing-moderate"),
      label="moderate visual-pacing-moderate",
    )
    .to_equal(true)
    s
    .expect(score_text(moderate.outcome), label="moderate-pacing score")
    .to_equal(Some(("95", @scoring.Grade::A)))
    s.expect(moderate.rule_problems.length()).to_equal(0)
  })
}

///|
test "user-docs pack scores opt-in doc_type rules through PolicyRoot and scoring" {
  let plan = load_user_docs_plan()
  let kb = @okf.discover(load_fixture("../rules/fixtures/user-docs/doc-types"))
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let unknown_keys = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "frontmatter-unknown-key")
    .collect()
  let good_tut = cards.get("/good-tutorial.md").unwrap()
  let good_ref = cards.get("/good-reference.md").unwrap()
  let bad_type = cards.get("/bad-type.md").unwrap()
  let bad_tut = cards.get("/bad-tutorial.md").unwrap()
  let bad_ts = cards.get("/bad-troubleshooting.md").unwrap()
  let bad_ref = cards.get("/bad-reference.md").unwrap()
  @expect.expect_all(s => {
    s.expect(unknown_keys.length(), label="frontmatter-unknown-key").to_equal(0)
    s
    .expect(score_text(good_tut.outcome), label="good-tutorial")
    .to_equal(Some(("100", @scoring.Grade::A)))
    s
    .expect(score_text(good_ref.outcome), label="good-reference")
    .to_equal(Some(("100", @scoring.Grade::A)))
    s
    .expect(score_text(bad_type.outcome), label="bad-type (-5)")
    .to_equal(Some(("95", @scoring.Grade::A)))
    s
    .expect(score_text(bad_tut.outcome), label="bad-tutorial (-8)")
    .to_equal(Some(("92", @scoring.Grade::A)))
    s
    .expect(score_text(bad_ts.outcome), label="bad-troubleshooting (-8)")
    .to_equal(Some(("92", @scoring.Grade::A)))
    s
    .expect(score_text(bad_ref.outcome), label="bad-reference (-8)")
    .to_equal(Some(("92", @scoring.Grade::A)))
    s.expect(bad_type.rule_problems.length()).to_equal(0)
    s.expect(bad_tut.rule_problems.length()).to_equal(0)
    s.expect(bad_ts.rule_problems.length()).to_equal(0)
    s.expect(bad_ref.rule_problems.length()).to_equal(0)
  })
}

///|
test "user-docs pack scores the web guides within the page and screenshot budgets" {
  let plan = load_user_docs_plan()
  let guides = [
    "web-ui.md", "instances.md", "home.md", "assist-setup.md", "products.md", "project-commands.md",
    "review-documents.md", "workflows-and-scoring.md", "workspace-checks.md", "agent-sessions.md",
  ]
  let docs = [("index.md", "---\nokf_version: \"0.3\"\n---\n# Docs\n")]
  for name in guides {
    let source = @fs.read_file_to_string("../docs/guides/" + name)
      .replace_all(old="\r\n", new="\n")
      .replace(old="---\ntitle:", new="---\ntype: Guide\ntitle:")
    docs.push((name, source))
  }
  let kb = @okf.discover(@okf.DocumentSet::of_texts(docs))
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let problems : Array[String] = []
  for finding in report.findings() {
    let rule = finding.rule.to_string()
    if finding.subject is PackSubject(_) ||
      rule == "user-docs-page-overload" ||
      rule == "user-docs-ui-needs-screenshots" {
      problems.push(kw_row(finding))
    }
  }
  @expect.expect_all(s => {
    s.expect(problems, label="unexpected guide findings").to_equal([])
    for name in guides {
      let result = cards.get("/" + name)
      s
      .expect(result is Some(_), label="\{name} has a scorecard")
      .to_equal(true)
      if result is Some(card) {
        s
        .expect(card.rule_problems.length(), label="\{name} rule problems")
        .to_equal(0)
        s.expect(card.error_findings, label="\{name} errors").to_equal(0)
        s
        .expect(score_text(card.outcome) is Some(_), label="\{name} scored")
        .to_equal(true)
      }
    }
  })
}

///|
/// Keep a large, many-line input for the fence scan even when guides get shorter.
test "user-docs pack flags an oversized guide with many fences without Rego budget errors" {
  let plan = load_user_docs_plan()
  let guide = StringBuilder()
  guide.write_string(
    "---\ntype: Guide\ntitle: Long guide\nsummary: A long guide.\nhas_ui: true\n---\n# Long guide\n\n",
  )
  guide.write_string(
    "![Toolbar](/assets/toolbar.png)\n\n![Panel](/assets/panel.png)\n\n",
  )
  for i in 0..<80 {
    guide.write_string("## Workspace \{i}\n\n")
    for _ in 0..<5 {
      guide.write_string(
        "Choose the workspace and open its list of projects.\n",
      )
    }
    guide.write_string("\n```shell\nmission-control project list\n```\n\n")
  }
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Docs\n"),
      ("long.md", guide.to_string()),
    ]),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let card = cards.get("/long.md").unwrap()
  let user_doc_rules = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string().has_prefix("user-docs-"))
    .map(f => f.rule.to_string())
    .collect()
  let pack_errors = report
    .findings()
    .iter()
    .filter(f => f.subject is PackSubject(_))
    .collect()
  @expect.expect_all(s => {
    s.expect(pack_errors.length(), label="pack/rego runtime errors").to_equal(0)
    s.expect(card.rule_problems.length(), label="rule problems").to_equal(0)
    s.expect(card.error_findings, label="error findings").to_equal(0)
    s
    .expect(
      user_doc_rules.contains("user-docs-page-overload"),
      label="flags the long guide as page-overload",
    )
    .to_equal(true)
    s
    .expect(
      user_doc_rules.contains("user-docs-ui-needs-screenshots"),
      label="embedded orientation screenshots satisfy the long guide requirement",
    )
    .to_equal(false)
    s.expect(score_text(card.outcome) is Some(_)).to_equal(true)
  })
}

///|
test "user-docs pack scores ui-no-shots defect fixture via PolicyRoot" {
  let plan = load_user_docs_plan()
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "index.md",
        @fs.read_file_to_string("../rules/fixtures/user-docs/defects/index.md"),
      ),
      (
        "ui-no-shots.md",
        @fs.read_file_to_string(
          "../rules/fixtures/user-docs/defects/ui-no-shots.md",
        ),
      ),
    ]),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let card = cards.get("/ui-no-shots.md").unwrap()
  let rules = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "user-docs-ui-needs-screenshots")
    .collect()
  @expect.expect_all(s => {
    s.expect(rules.length(), label="ui-needs-screenshots count").to_equal(1)
    s.expect(card.rule_problems.length(), label="rule problems").to_equal(0)
    s
    .expect(score_text(card.outcome), label="ui-no-shots (-10)")
    .to_equal(Some(("90", @scoring.Grade::A)))
  })
}

///|
test "user-docs pack enforces UI screenshot boundaries and multiline HTML img via PolicyRoot" {
  let plan = load_user_docs_plan()
  fn long_ui_body(extra_words : Int32, shots : Int32) -> String {
    let sb = StringBuilder()
    sb.write_string(
      "---\ntype: Guide\ntitle: Long UI\nsummary: Long UI guide.\nhas_ui: true\n---\n# Long UI\n\n## Part One\n\n",
    )
    if shots >= 1 {
      sb.write_string("![First view](/assets/one.png)\n\n")
    }
    if shots >= 2 {
      sb.write_string("![Second view](/assets/two.png)\n\n")
    }
    sb.write_string("## Part Two\n\n")
    for idx in 0..<extra_words {
      if idx > 0 && idx % 60 == 0 {
        sb.write_string("\n\n- item\n\n")
      }
      sb.write_string("word ")
    }
    sb.write_string("\n")
    sb.to_string()
  }
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# UI Boundary Tests\n"),
      (
        "three-terms.md", "---\ntype: Guide\ntitle: Three\nsummary: Three terms.\n---\n# Three\n\nOpen the sidebar, click the button, and inspect the tab.\n",
      ),
      (
        "four-terms.md", "---\ntype: Guide\ntitle: Four\nsummary: Four terms.\n---\n# Four\n\nOpen the sidebar, click the button, inspect the tab, and open the drawer.\n",
      ),
      (
        "tag-ui.md", "---\ntype: Guide\ntitle: Tag UI\nsummary: Tagged UI.\ntags:\n- ui\n---\n# Tag UI\n\nShort guide without screenshots.\n",
      ),
      (
        "multiline-img.md", "---\ntype: Guide\ntitle: HTML Img\nsummary: Multiline img.\nhas_ui: true\n---\n# HTML Img\n\n<img\n  src=\"/assets/home.png\"\n  alt=\"Home\">\n",
      ),
      ("over-1200-one.md", long_ui_body(1210, 1)),
      ("over-1200-two.md", long_ui_body(1210, 2)),
    ]),
  )
  let (report, _, _) = score_bundle_docs(plan, kb)
  fn flagged(doc_path : String) -> Bool {
    report
    .findings()
    .iter()
    .any(f => {
      f.rule.to_string() == "user-docs-ui-needs-screenshots" &&
      (match f.subject {
        InBundle(_, p) => p.to_string() == doc_path
        _ => false
      })
    })
  }
  @expect.expect_all(s => {
    s
    .expect(flagged("/three-terms.md"), label="3 UI terms do not flag")
    .to_equal(false)
    s.expect(flagged("/four-terms.md"), label="4 UI terms flag").to_equal(true)
    s.expect(flagged("/tag-ui.md"), label="tags:\\n- ui flags").to_equal(true)
    s
    .expect(flagged("/multiline-img.md"), label="multiline <img> clears rule")
    .to_equal(false)
    s
    .expect(flagged("/over-1200-one.md"), label=">1200 words with 1 shot flags")
    .to_equal(true)
    s
    .expect(
      flagged("/over-1200-two.md"),
      label=">1200 words with 2 shots clears",
    )
    .to_equal(false)
  })
}

///|
test "user-docs pack matches five-backtick closing fence length and ignores inner 4-backtick lines" {
  let plan = load_user_docs_plan()
  let doc =
    #|---
    #|type: Guide
    #|title: Nested Fences
    #|summary: Shows a five-backtick block containing a four-backtick line and an empty-alt image.
    #|---
    #|# Nested Fences
    #|
    #|`````markdown
    #|sample
    #|````
    #|![](example.png)
    #|`````
    #|
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Nested Fences\n"),
      ("nested.md", doc),
    ]),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let card = cards.get("/nested.md").unwrap()
  let doc_findings = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string().has_prefix("user-docs-"))
    .collect()
  @expect.expect_all(s => {
    s
    .expect(
      doc_findings.length(),
      label="no user-docs findings inside 5-backtick block",
    )
    .to_equal(0)
    s.expect(card.error_findings, label="zero error findings").to_equal(0)
    s
    .expect(card.rule_problems.length(), label="zero rule problems")
    .to_equal(0)
    s
    .expect(score_text(card.outcome), label="score 100 Grade A")
    .to_equal(Some(("100", @scoring.Grade::A)))
  })
}

///|
test "a blank line only continues a list item when the next paragraph is indented" {
  let plan = load_user_docs_plan()
  let paragraph = "word ".repeat(40)
  for indent in ["  ", ""] {
    let text = "---\ntype: Guide\ntitle: Lists\nsummary: Lists.\n---\n# Lists\n\n- " +
      paragraph +
      "\n\n" +
      indent +
      paragraph +
      "\n"
    let kb = @okf.discover(
      @okf.DocumentSet::of_texts([
        ("index.md", "---\nokf_version: \"0.3\"\n---\n# Examples\n"),
        ("guide.md", text),
      ]),
    )
    let (report, cards, _) = score_bundle_docs(plan, kb)
    let long = report
      .findings()
      .iter()
      .any(f => f.rule.to_string() == "user-docs-long-list-item")
    @expect.expect_all(s => {
      s
      .expect(cards.get("/guide.md").unwrap().rule_problems.length())
      .to_equal(0)
      s.expect(long).to_equal(!indent.is_empty())
    })
  }
}

///|
test "user-docs separates HTML images and counts mixed list indentation" {
  let plan = load_user_docs_plan()
  let paragraph = "word ".repeat(80)
  let text = "---\ntype: Guide\ntitle: Reading\nsummary: Reading guide.\n---\n# Reading\n\n" +
    paragraph +
    "\n\n<img\n src=\"a.png\" alt=\"A\">\n\n" +
    paragraph +
    "\n\n- " +
    "word ".repeat(59) +
    "\n\t  x y z\n\n~~~sh\n![](foo)\n\n"
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Examples\n"),
      ("guide.md", text),
    ]),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let rules = report.findings().iter().map(f => f.rule.to_string()).collect()
  @expect.expect_all(s => {
    s.expect(cards.get("/guide.md").unwrap().rule_problems.length()).to_equal(0)
    s.expect(rules.contains("user-docs-prose-run-moderate")).to_equal(false)
    s.expect(rules.contains("user-docs-long-list-item")).to_equal(true)
    s.expect(rules.contains("user-docs-image-missing-alt")).to_equal(false)
  })
}

///|
test "user-docs pack numbers unlabeled fences in source order and ignores examples" {
  let plan = load_user_docs_plan()
  let doc =
    #|---
    #|type: Guide
    #|title: Two examples
    #|summary: Check the second example.
    #|---
    #|# Two examples
    #|
    #|```math
    #|![](not-a-picture.png)
    #|```
    #|
    #|~~~~~
    #|# Example only
    #|~~~~~
    #|
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Examples\n"),
      ("guide.md", doc),
    ]),
  )
  let (report, cards, _) = score_bundle_docs(plan, kb)
  let card = cards.get("/guide.md").unwrap()
  let messages = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string().has_prefix("user-docs-"))
    .map(f => f.message)
    .collect()
  @expect.expect_all(s => {
    s.expect(messages).to_equal(["fenced code block #2 has no language tag"])
    s.expect(card.rule_problems.length()).to_equal(0)
    s.expect(score_text(card.outcome)).to_equal(Some(("95", @scoring.Grade::A)))
  })
}
