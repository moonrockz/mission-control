///|
test "a run with no triggers is distinct from a damaged snapshot" {
  let text =
    #|id: budget-review
    #|on:
    #|  event: run.health_changed
    #|  to: OffPlan
    #|action:
    #|  kind: enlist_agent
    #|  role: delivery-manager
    #|policy: automatic
  let rule = @workflows.Trigger::parse(text)
  let snapshot = encode_trigger_snapshot([rule])
  @expect.expect(decode_trigger_snapshot("run", 1L, Some(snapshot))).to_equal([
    rule,
  ])
  @expect.expect(decode_trigger_snapshot("run", 1L, None)).to_equal([])
  guard snapshot is Object(fields) else { fail("missing snapshot") }
  let altered = fields.copy()
  altered["sha256"] = Json::string("0".repeat(64))
  let missing = fields.copy()
  missing.remove("definitions")
  let future = fields.copy()
  future["version"] = Json::number(2)
  for
    bad in [
      Json::null(),
      Json::object(altered),
      Json::object(missing),
      Json::object(future),
      encode_trigger_snapshot([]),
      encode_trigger_snapshot([rule, rule]),
    ] {
    let rejected = try {
      ignore(decode_trigger_snapshot("run", 1L, Some(bad)))
      false
    } catch {
      MalformedEvent(stream="run", sequence=1L, ..) => true
      _ => false
    }
    @expect.expect(rejected).to_equal(true)
  }
}
