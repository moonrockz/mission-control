///|
/// The error that `f` raises, as a debug string, or `"ok"` when it does not raise.
fn outcome(f : () -> Unit raise) -> String {
  try f() catch {
    e => @debug.to_string(e)
  } noraise {
    _ => "ok"
  }
}

///|
test "rule names are lower-case kebab case" {
  for text in ["a", "concept-missing-type", "rule-2"] {
    assert_eq(@knowledge.RuleName(text).to_string(), text)
  }
  for text in ["", "-a", "a-", "a--b", "A", "a_b", "a b"] {
    assert_eq(
      outcome(() => @knowledge.RuleName(text) |> ignore),
      @debug.to_string(@knowledge.RuleDefinitionError::InvalidRuleName(text)),
    )
  }
}

///|
test "a validation config keeps its own copy of the lists" {
  let disabled = [@knowledge.RuleName("concept-missing-type")]
  let config = @knowledge.ValidationConfig(disabled~)
  disabled.push(@knowledge.RuleName("orphan-concept"))
  assert_eq(config.disabled().length(), 1)
}
