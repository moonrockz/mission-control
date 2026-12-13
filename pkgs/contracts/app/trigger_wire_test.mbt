///|
test "payload-free trigger operations use string tags" {
  let pause : @app.TriggerControl = Pause
  let list : @app.TriggerQuery = List
  let budget : @app.TriggerExample = CommitBudget
  assert_eq(ToJson::to_json(pause), Json::string("Pause"))
  assert_eq(ToJson::to_json(list), Json::string("List"))
  assert_eq(ToJson::to_json(budget), Json::string("CommitBudget"))
  let original : @app.TriggerExample = @json.from_json(
    Json::string("CommitBudget"),
  )
  assert_eq(original, budget)
}

///|
test "an evaluation reply requires a known policy, conditions and nullable request" {
  let valid =
    #|{"matches":true,"conditions":"match","operation":"trigger.check","policy":"preauthorized","rights":[],"missing":[],"paused":false,"request":null}
  let decoded : @app.TriggerEvaluation = @json.from_json(@json.parse(valid))
  assert_eq(decoded.request, None)
  for
    raw in [
      valid.replace(old="preauthorized", new="later"),
      valid.replace(old="\"match\"", new="\"maybe\""),
      valid.replace(old=",\"request\":null", new=""),
    ] {
    let json = @json.parse(raw)
    try {
      let _ : @app.TriggerEvaluation = @json.from_json(json)
    } catch {
      _ => ()
    } noraise {
      _ => fail("accepted an invalid evaluation")
    }
  }
}
