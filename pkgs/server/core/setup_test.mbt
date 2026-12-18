///|
test "same-name people keep distinct team memberships" {
  let first : @app.Party = {
    kind: Individual,
    name: "Alex Kim",
    identifier: Some("A"),
  }
  let second = { ..first, identifier: Some("B"), }
  let team : @app.Party = { kind: Team, name: "Research", identifier: None, }
  let other = { ..team, name: "Support", }
  let a : @app.PartyLink = { party: first, relation: Some(MemberOf(team)), }
  let b : @app.PartyLink = { party: second, relation: Some(MemberOf(other)), }
  let prior = @core.apply_setup(@app.SetupData::empty(), Record(a))
  let saved = @core.apply_setup(prior, Record(b))
  assert_eq(saved.records.length(), 4)
  assert_true(saved.records.contains(a))
  assert_true(saved.records.contains(b))
  assert_false(saved.records.contains({ ..a, party: second, }))
}

///|
test "setup refuses invalid records and keeps ownership explicit" {
  let empty = @app.SetupData::empty()
  let team : @app.Party = { kind: Team, name: "Research", identifier: None, }
  let saved = @core.apply_setup(empty, Record({ party: team, relation: None, }))
  assert_eq(saved.records, [{ party: team, relation: None, }])
  for
    action in [
      @app.SetupAction::Persona("admin"),
      Record({ party: { ..team, name: " ", }, relation: None, }),
      Record({ party: team, relation: Some(PartOf(team)), }),
      Record({
        party: team,
        relation: Some(Owns({ name: "Unknown", source: None, })),
      }),
    ] {
    let result = Ok(@core.apply_setup(saved, action)) catch { err => Err(err) }
    assert_true(result is Err(_))
  }
}

///|
test "ownership follows the source document across a product rename" {
  let source : @app.CatalogSource = {
    target: {
      project: @app.ProjectId("urn:mc:proj:p-00000001"),
      workspace: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    },
    bundle: "kb",
    document: "/product.md",
  }
  let p : @app.SetupProduct = { name: "Before", source: Some(source), }
  let link : @app.ProductLink = {
    product: p,
    project: Some(source.target.project),
    component: None,
  }
  let team : @app.Party = { kind: Team, name: "Research", identifier: None, }
  let linked = @core.apply_setup(@app.SetupData::empty(), Product(link))
  let owned = @core.apply_setup(
    linked,
    Record({ party: team, relation: Some(Owns(p)), }),
  )
  for title in [" ", "two\nlines", "control\u007f"] {
    let unusable = { ..p, name: title, }
    assert_eq(@core.refresh_catalog(owned, [unusable]), owned)
  }
  let renamed = { ..p, name: "After", }
  let refreshed = @core.refresh_catalog(owned, [renamed])
  let person : @app.Party = {
    kind: Individual,
    name: "Morgan",
    identifier: None,
  }
  let position : @app.PartyLink = {
    party: person,
    relation: Some(Holds({ role: DirectorOfProduct, group: team, })),
  }
  let applied = @core.apply_setup(
    refreshed,
    Directory(owned.review_directory(person, [position])),
  )
  assert_true(applied.records.contains(position))
  assert_eq(applied.records[0], refreshed.records[0])
  assert_eq(refreshed.records[0].summary(), "Research owns " + renamed.label())
  assert_eq(@core.apply_setup(refreshed, Product(link)), refreshed)
  let other = {
    ..source,
    target: {
      ..source.target,
      workspace: @app.WorkspaceId("urn:mc:ws:w-00000002"),
    },
  }
  let same_title = { ..renamed, source: Some(other), }
  let both = @core.apply_setup(
    refreshed,
    Product({ ..link, product: same_title, }),
  )
  let choices = both.linked_products()
  assert_eq(choices.length(), 2)
  assert_false(choices[0].label() == choices[1].label())
  let second = @core.apply_setup(
    both,
    Record({ party: team, relation: Some(Owns(choices[1])), }),
  )
  assert_eq(
    second.records[1].relation,
    Some(@app.PartyRelation::Owns(same_title)),
  )
  assert_eq(@core.parse_setup(second), second)
}

///|
test "setup accepts only single-line names within the inclusive limit" {
  for size in [0, 1, 80, 81] {
    let name = Array::make(size, "x").join("")
    let party : @app.Party = { kind: Team, name, identifier: None, }
    let saved = Ok(
      @core.apply_setup(
        @app.SetupData::empty(),
        Record({ party, relation: None, }),
      ),
    ) catch {
      err => Err(err)
    }
    assert_eq(saved is Ok(_), size == 1 || size == 80)
    let product : @app.SetupProduct = { name, source: None, }
    let linked = Ok(
      @core.apply_setup(
        @app.SetupData::empty(),
        Product({ product, component: None, project: None, }),
      ),
    ) catch {
      err => Err(err)
    }
    assert_eq(linked is Ok(_), size == 1 || size == 80)
  }
}

///|
test "an existing directory entry requires separate confirmation even when names collide" {
  let p : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let existing = @core.apply_setup(
    @app.SetupData::empty(),
    Record({ party: p, relation: None, }),
  )
  let raw =
    #|{"id":"123","login":"sam"}
  let id = @core.github_user(raw)
  let link : @app.IdentityLink = { person: p, identity: id, }
  let other : @app.GitHubIdentity = { id: "456", login: "other", }
  assert_true(
    (Some(@core.link_personal_identity(existing, LinkNew(link), id)) catch {
      _ => None
    })
    is None,
  )
  assert_true(
    (Some(@core.link_personal_identity(existing, ConfirmExisting(link), other)) catch {
      _ => None
    })
    is None,
  )
  let renamed = { ..id, login: "renamed", }
  assert_eq(
    @core.link_personal_identity(existing, ConfirmExisting(link), renamed).account.unwrap().identities,
    [renamed],
  )
  assert_true(
    (Some(
      @core.link_personal_identity(existing, ConfirmExisting(link), {
        ..other,
        login: id.login,
      }),
    ) catch {
      _ => None
    })
    is None,
  )
  let first = @core.link_personal_identity(existing, ConfirmExisting(link), id)
  let both = @core.link_personal_identity(
    first,
    ConfirmExisting({ ..link, identity: other, }),
    other,
  )
  assert_eq(both.account.unwrap().identities, [id, other])
  let removed = @core.apply_setup(
    @core.apply_setup(both, Unlink(id)),
    Unlink(other),
  )
  assert_eq(removed.records, existing.records)
  assert_eq(removed.account.unwrap().identities, [])
  assert_eq(
    @core.link_personal_identity(removed, ConfirmExisting(link), id),
    first,
  )
  assert_true(
    (Some(
      @core.link_personal_identity(
        removed,
        LinkNew({ ..link, person: { ..p, identifier: Some("B"), }, }),
        id,
      ),
    ) catch {
      _ => None
    })
    is None,
  )
  assert_eq(@core.parse_setup(both), both)
}

///|
test "only a public user ID and a valid login can form a verified subject" {
  for size in [0, 1, 19, 20, 21] {
    let id = "1".repeat(size)
    let text = ToJson::to_json(@app.GitHubIdentity::{ id, login: "example", }).stringify()
    assert_eq(
      (Some(@core.github_user(text)) catch { _ => None }) is Some(_),
      size > 0 && size <= 20,
    )
  }
  for
    text in [
      "", "{}", "{\"id\":\"0\",\"login\":\"user\"}", "{\"id\":\"123\",\"login\":\"bad user\"}",
      "{\"id\":\"-1\",\"login\":\"user\"}",
    ] {
    assert_true((Some(@core.github_user(text)) catch { _ => None }) is None)
  }
}

///|
test "GitHub REST IDs retain adjacent integers beyond the exact Double range" {
  for id in ["9007199254740992", "9007199254740993", "99999999999999999999"] {
    let user = @core.github_rest_user(
      "{\"login\":\"sam\",\"id\":\{id},\"extra\":{\"id\":4}}",
    )
    assert_eq(user.id, id)
    assert_eq(user, @core.github_user("{\"id\":\"\{id}\",\"login\":\"sam\"}"))
  }
}

///|
test "GitHub rejects ambiguous IDs, duplicate fields and the wrong wire format" {
  for
    id in [
      "0", "09", "-1", "1.0", "1e0", "1E+2", "100000000000000000000", "\"1\"", "null",
      "true", "{}", "[]", "2,\"id\":1", "2,\"\\u0069d\":1", "2,\"login\":\"other\"",
    ] {
    let text = "{\"login\":\"sam\",\"id\":\{id}}"
    assert_true(
      (Some(@core.github_rest_user(text)) catch { _ => None }) is None,
    )
  }
  for
    text in [
      "{\"id\":1,\"login\":\"sam\"}", "{\"id\":\"1\",\"\\u0069d\":\"2\",\"login\":\"sam\"}",
    ] {
    assert_true((Some(@core.github_user(text)) catch { _ => None }) is None)
  }
}

///|
test "team edits preserve other memberships, group links and independent owners" {
  let a : @app.Party = {
    kind: Individual,
    name: "Alex",
    identifier: Some("1"),
  }
  let b = { ..a, identifier: Some("2"), }
  let tech : @app.Party = { kind: Team, name: "Tech", identifier: None, }
  let ops = { ..tech, name: "Ops", }
  let group = { ..tech, kind: Company, name: "Company", }
  let product : @app.SetupProduct = { name: "Existing", source: None, }
  let mut data = @core.apply_setup(
    @app.SetupData::empty(),
    Product({ product, project: None, component: None, }),
  )
  for party in [a, b, tech, ops, group] {
    data = @core.apply_setup(data, Record({ party, relation: None, }))
  }
  let at : @app.PartyLink = { party: a, relation: Some(MemberOf(tech)), }
  let bt = { ..at, party: b, }
  let ao = { ..at, relation: Some(MemberOf(ops)), }
  let own = { ..at, relation: Some(Owns(product)), }
  let parent : @app.PartyLink = {
    party: tech,
    relation: Some(@app.PartyRelation::PartOf(group)),
  }
  let joined = @core.apply_setup(
    data,
    Directory(data.review_directory(a, [at, ao, own])),
  )
  let edit = joined.review_directory(tech, [at, bt, parent])
  let saved = @core.apply_setup(joined, Directory(edit))
  assert_false(saved.records.contains(at))
  for link in [bt, ao, own, parent] {
    assert_true(saved.records.contains(link))
  }
  assert_true(
    (Some(@core.apply_setup(saved, Directory(edit))) catch { _ => None })
    is None,
  )
  assert_eq(@core.parse_setup(saved), saved)
}

///|
test "leadership requires a reviewed Individual and an existing group" {
  let team : @app.Party = { kind: Team, name: "Research", identifier: None, }
  let person : @app.Party = {
    kind: Individual,
    name: "Sam",
    identifier: Some("west"),
  }
  let with_team = @core.apply_setup(
    @app.SetupData::empty(),
    Record({ party: team, relation: None, }),
  )
  let prior = @core.apply_setup(with_team, Persona("engineering-director"))
  let lead : @app.PartyLink = {
    party: person,
    relation: Some(Holds({ role: TeamLead, group: team, })),
  }
  let tech = {
    ..lead,
    relation: Some(Holds({ role: EngineeringLead, group: team, })),
  }
  let edit = prior.review_directory(person, [lead, tech])
  let saved = @core.apply_setup(prior, Directory(edit))
  let removed = @core.apply_setup(
    saved,
    Directory(saved.review_directory(person, [lead])),
  )
  @expect.expect_all(s => {
    s
    .expect(removed.records.contains(tech), label="technical role retained")
    .to_be_true()
    s
    .expect(removed.records.contains(lead), label="coordination role removed")
    .to_equal(false)
    s
    .expect(removed.records.length(), label="no implied membership")
    .to_equal(2)
    s.expect(removed.persona, label="no persona switch").to_equal(prior.persona)
    s.expect(removed.account, label="no account").to_equal(None)
  })
  let missing = { ..team, identifier: Some("elsewhere"), }
  for
    action in [
      @app.SetupAction::Record(lead),
      Directory(edit),
      Directory(saved.review_directory(team, [{ ..lead, party: team, }])),
      Directory(
        saved.review_directory(person, [
          { ..lead, relation: Some(Holds({ role: TeamLead, group: person, })), },
        ]),
      ),
      Directory(
        saved.review_directory(person, [
          {
            ..lead,
            relation: Some(Holds({ role: TeamLead, group: missing, })),
          },
        ]),
      ),
    ] {
    let result = Ok(@core.apply_setup(saved, action)) catch { err => Err(err) }
    @expect.expect(result is Err(_)).to_be_true()
  }
  let dangling = { ..saved, records: [lead], }
  @expect.expect(
    (Some(@core.parse_setup(dangling)) catch { _ => None }) is None,
  ).to_be_true()
}

///|
test "an Account without an Individual links GitHub and changes no directory record" {
  let id : @app.GitHubIdentity = { id: "123", login: "sam", }
  let other : @app.GitHubIdentity = { id: "456", login: "other", }
  let person : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let start = @core.apply_setup(
    @app.SetupData::empty(),
    Record({ party: person, relation: None, }),
  )
  let link = (data, action, verified) => {
    Some(@core.link_personal_identity(data, action, verified)) catch {
      _ => None
    }
  }
  guard link(start, LinkAccount(id), id) is Some(first) &&
    link(first, LinkAccount(other), other) is Some(both) else {
    fail("expected two links")
  }
  assert_eq(both.account, Some({ person: None, identities: [id, other], }))
  assert_eq(both.records, start.records)
  assert_eq(@core.parse_setup(both), both)
  assert_eq(@json.from_json(ToJson::to_json(both)), both)
  // A later link can name the Individual, and the earlier links stay.
  let named : @app.IdentityLink = { person, identity: id, }
  guard link(both, ConfirmExisting(named), id) is Some(joined) else {
    fail("expected the Individual")
  }
  assert_eq(
    joined.account,
    Some({ person: Some(person), identities: [other, id], }),
  )
  assert_true(link(start, LinkAccount(id), other) is None)
  // An Account with an Individual links through that Individual.
  guard link(start, ConfirmExisting(named), id) is Some(owner) else {
    fail("expected a link")
  }
  assert_true(link(owner, LinkAccount(other), other) is None)
  // Nothing remains of the Account in the setup after its last link.
  let removed = @core.apply_setup(
    @core.apply_setup(both, Unlink(id)),
    Unlink(other),
  )
  assert_eq(removed, start)
  let damaged = Some(
    @core.parse_setup({
      ..start,
      account: Some({ person: None, identities: [], }),
    }),
  ) catch {
    _ => None
  }
  assert_true(damaged is None)
}

///|
test "a user selects and changes their Individual without a change of links or records" {
  let individual = (name : String) => @app.Party::{
    kind: Individual,
    name,
    identifier: None,
  }
  let (sam, lee) = (individual("Sam"), individual("Lee"))
  let team : @app.Party = { kind: Team, name: "Research", identifier: None, }
  let mut data = @app.SetupData::empty()
  for party in [sam, lee, team] {
    data = @core.apply_setup(data, Record({ party, relation: None, }))
  }
  data = @core.apply_setup(data, Skip({ project: None, step: "profile", }))
  let choose = (data, person, before) => {
    Some(@core.apply_setup(data, ChooseIndividual({ person, before, }))) catch {
      _ => None
    }
  }
  guard choose(data, sam, None) is Some(first) else { fail("no Individual") }
  assert_eq(first.account, Some({ person: Some(sam), identities: [], }))
  assert_eq(first.records, data.records)
  assert_true(first.skipped.is_empty())
  assert_eq(@core.parse_setup(first), first)
  let identities : ReadOnlyArray[@app.GitHubIdentity] = [
    { id: "7", login: "sam", },
    { id: "8", login: "sam-work", },
  ]
  for person in [None, Some(sam)] {
    let linked = { ..data, account: Some({ person, identities, }), }
    guard choose(linked, lee, person) is Some(changed) else {
      fail("no change")
    }
    assert_eq(changed.account, Some({ person: Some(lee), identities, }))
    assert_eq(changed.records, data.records)
  }
  // A stale review, a group and a person without a record change nothing.
  assert_true(choose(first, lee, None) is None)
  assert_true(choose(first, lee, Some(lee)) is None)
  assert_true(choose(data, team, None) is None)
  assert_true(choose(data, individual("Ann"), None) is None)
}
