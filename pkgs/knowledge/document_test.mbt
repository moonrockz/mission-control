///|
test "validation reports malformed expiry dates" {
  let now = @okf.Instant::parse("2026-06-01T00:00:00Z").unwrap()
  let set = @okf.DocumentSet::of_texts([
    (
      "metrics/bad.md", "---\ntype: Metric\ntitle: Bad\ndescription: Bad.\nstale_after: [soon]\n---\n",
    ),
  ])
  let k = @okf.Knowledge([@okf.load_bundle(set)])
  let report = @knowledge.validate(
    k,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @okf.FixedClock(now),
  )
  assert_true(
    report.findings().any(f => f.rule.to_string() == "stale-after-malformed"),
  )
}
