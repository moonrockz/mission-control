///|
test "draft_improvement pins exact content and identifies an attempted approval" {
  let id = "a".repeat(64)
  for
    mode in [
      "mode: child, target: current", "mode: independent, target: {product: editor}",
      "mode: independent, target: {work: task-1}",
    ] {
    let text = "{id: learn, on: {event: run.started}, action: {kind: draft_improvement, \{mode}, learnings: [\{id}], change: raise, measure: rate}, policy: automatic}"
    let rule = @workflows.Trigger::parse(text)
    assert_eq(@workflows.Trigger::parse(rule.canonical()), rule)
    assert_true(
      @workflows.Trigger::parse(text.replace(old="rate", new="duration")).revision() !=
      rule.revision(),
    )
    for
      invalid in [
        text.replace(old="rate", new="rate,\n  approve: true"),
        text.replace(old=id, new="bad"),
        text.replace(old="rate", new="\"two\\nlines\""),
        text.replace(old=mode, new="mode: child, target: other"),
        text.replace(old=id, new=""),
      ] {
      let rejected = try {
        ignore(@workflows.Trigger::parse(invalid))
        false
      } catch {
        WorkflowPackError(line~, ..) =>
          if invalid.contains("approve:") {
            line == 2
          } else {
            true
          }
      }
      assert_true(rejected)
    }
  }
}
