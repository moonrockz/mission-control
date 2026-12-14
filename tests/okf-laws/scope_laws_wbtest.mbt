///|
/// Valid-by-construction selector input for property-based scope laws.
#derive(Debug)
priv struct SelectorCase {
  kind : Int32
  segments : Array[String]
  wildcard_pos : Int32
  target_kind_idx : Int32
}

///|
let scope_segments : Array[String] = ["kb", "docs", "design", "notes", "gen"]

///|
let scope_kinds : Array[@packs.TargetKind] = [
  RootIndex,
  SubIndex,
  Log,
  Concept,
  NonConcept,
  Stray,
]

///|
impl @quickcheck.Arbitrary for SelectorCase with fn arbitrary(size, rs) {
  let kind = rs.split().next_positive_int() % 4
  let seg_count = rs.split().next_positive_int() % size.min(4).max(1) + 1
  let segments : Array[String] = []
  let mut cur = rs.split()
  for _ in 0..<seg_count {
    cur = cur.split()
    segments.push(
      scope_segments[cur.next_positive_int() % scope_segments.length()],
    )
  }
  let wildcard_pos = rs.split().next_positive_int() % 4
  let target_kind_idx = rs.split().next_positive_int() % scope_kinds.length()
  { kind, segments, wildcard_pos, target_kind_idx, }
}

///|
impl @shrink.Shrink for SelectorCase with fn shrink(self) {
  let out : Array[SelectorCase] = []
  if self.segments.length() > 1 {
    let shorter = self.segments[:self.segments.length() - 1].to_owned()
    out.push({ ..self, segments: shorter, })
  }
  out.iter()
}

///|
fn SelectorCase::to_selector_text(self : SelectorCase) -> String {
  let joined = self.segments.join("/")
  match self.kind {
    0 => "bundle:" + joined
    1 => "kind:" + scope_kinds[self.target_kind_idx].text()
    2 => "tree:" + joined
    _ =>
      match self.wildcard_pos {
        0 => "path:" + joined + "/**"
        1 => "path:" + joined + "/*.md"
        2 => "path:**/" + self.segments[self.segments.length() - 1] + ".md"
        _ => "path:" + joined + "/note.md"
      }
  }
}

///|
test "law: TargetSelector parse and text round-trip canonically" {
  @expect.for_all(
    (input : SelectorCase) => {
      let text = input.to_selector_text()
      let parsed = @packs.TargetSelector(text)
      let reparsed = @packs.TargetSelector(parsed.text())
      @expect.expect_all(s => {
        s.expect(parsed.text()).to_equal(text)
        s.expect(reparsed).to_equal(parsed)
        s.expect(@packs.TargetSelector::parse(text)).to_equal(Some(parsed))
      })
    },
    count=120,
    max_size=16,
    max_shrinks=50,
    seed=4101,
  )
}

///|
test "law: TargetSelector rejects invalid prefixes, paths, wildcards, and kinds with typed errors" {
  let cases : Array[(String, String)] = [
    ("kb/docs", "missing"),
    ("glob:kb/**", "prefix"),
    ("tree:kb/../other", "path"),
    ("tree:kb\\docs", "path"),
    ("tree:/kb", "path"),
    ("tree:kb/", "path"),
    ("path:kb/**a/b.md", "path"),
    ("tree:kb/*", "wildcard"),
    ("bundle:kb/*", "wildcard"),
    ("kind:unknown_doc", "kind"),
  ]
  @expect.expect_all(s => {
    for pair in cases {
      let (raw, expected) = pair
      let tag = try {
        ignore(@packs.TargetSelector(raw))
        "ok"
      } catch {
        @packs.MissingPrefix(_) => "missing"
        @packs.UnknownPrefix(_) => "prefix"
        @packs.InvalidPath(_) => "path"
        @packs.DisallowedWildcard(_) => "wildcard"
        @packs.UnknownKind(_) => "kind"
      }
      s.expect(tag).to_equal(expected)
      s.expect(@packs.TargetSelector::parse(raw) is None).to_equal(true)
    }
  })
}

///|
test "law: shared exclusions dominate positive targets and empty targets match nothing" {
  @expect.for_all(
    (input : SelectorCase) => {
      let root = input.segments.join("/")
      let doc_path = root + "/doc.md"
      let rule_name = @knowledge.RuleName("check-doc")
      let rule = @knowledge.Rule::Rule(rule_name, Warning, _ => [])
      let target_sel = @packs.TargetSelector("tree:" + root)
      let excl_sel = @packs.TargetSelector("path:" + doc_path)
      let plan_dominated = @packs.RulePlan::merge(
        [@knowledge.RuleSet("s", [rule])],
        @packs.PolicyLayer(scopes=[
          { field: Targets(rule_name), selectors: [target_sel], origin: None, },
          { field: Shared, selectors: [excl_sel], origin: None, },
        ]),
        [],
      )
      let plan_empty = @packs.RulePlan::merge(
        [@knowledge.RuleSet("s", [rule])],
        @packs.PolicyLayer(scopes=[
          { field: Targets(rule_name), selectors: [], origin: None, },
        ]),
        [],
      )
      let r_dom = plan_dominated.rule(rule_name).unwrap()
      let r_empty = plan_empty.rule(rule_name).unwrap()
      @expect.expect_all(s => {
        s.expect(r_dom.includes(doc_path, Some(root), Concept)).to_equal(false)
        s
        .expect(r_dom.includes(root + "/other.md", Some(root), Concept))
        .to_equal(true)
        s
        .expect(r_empty.includes(doc_path, Some(root), Concept))
        .to_equal(false)
      })
    },
    count=80,
    max_size=12,
    max_shrinks=40,
    seed=4102,
  )
}
