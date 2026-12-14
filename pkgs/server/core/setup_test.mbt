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
