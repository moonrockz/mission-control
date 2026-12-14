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

///|
test "law: either end of a membership edits the same edge and unlink preserves it" {
  @expect.for_all(
    (n : UInt32) => {
      let person : @app.Party = {
        kind: Individual,
        name: "Alex",
        identifier: Some(n.to_string()),
      }
      let team : @app.Party = {
        kind: Team,
        name: "Research",
        identifier: None,
      }
      let identity : @app.GitHubIdentity = {
        id: "1" + n.to_string(),
        login: "user",
      }
      let start = @core.apply_setup(
        @app.SetupData::empty(),
        Record({ party: team, relation: None, }),
      )
      let data = @core.link_personal_identity(
        start,
        LinkNew({ person, identity, }),
        identity,
      )
      let link : @app.PartyLink = {
        party: person,
        relation: Some(MemberOf(team)),
      }
      let by_person = @core.apply_setup(
        data,
        Directory(data.review_directory(person, [link])),
      )
      let by_team = @core.apply_setup(
        data,
        Directory(data.review_directory(team, [link])),
      )
      let detached = @core.apply_setup(by_team, Unlink(identity))
      let decoded : @app.SetupData = @json.from_json(ToJson::to_json(detached))
      @expect.expect_all(s => {
        s.expect(by_team, label="both editors").to_equal(by_person)
        s
        .expect(decoded.records, label="relationships survive unlink")
        .to_equal(by_person.records)
        s
        .expect(decoded.account.unwrap().person, label="same person")
        .to_equal(person)
        s
        .expect(data.records.contains(link), label="previous value")
        .to_equal(false)
      })
    },
    count=100,
    max_size=24,
    seed=0x5e7002UL,
  )
}
