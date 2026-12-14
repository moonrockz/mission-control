///|
test "law: saving a setup record twice is idempotent and its wire form round trips" {
  @expect.for_all(
    (id : UInt32) => {
      let party : @app.Party = {
        kind: Individual,
        name: "Alex Kim",
        identifier: Some(id.to_string()),
      }
      let team : @app.Party = {
        kind: Team,
        name: "Engineering",
        identifier: None,
      }
      let change : @app.SetupAction = Record({
        party,
        relation: Some(MemberOf(team)),
      })
      let empty = @app.SetupData::empty()
      let once = @core.apply_setup(empty, change)
      let twice = @core.apply_setup(once, change)
      let decoded : @app.SetupData = @json.from_json(ToJson::to_json(twice))
      @expect.expect_all(s => {
        s.expect(once, label="repeat save").to_equal(twice)
        s.expect(decoded, label="wire round trip").to_equal(once)
        s.expect(empty.records.length(), label="previous state").to_equal(0)
        s
        .expect(twice.records.length(), label="one team and one member")
        .to_equal(2)
      })
    },
    count=100,
    max_size=24,
    seed=0x5e7001UL,
  )
}
