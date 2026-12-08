///|
fn slice_role(text : String, r : @ears.RoleRange) -> String {
  text[r.start():r.end()].to_owned()
}

///|
test "role ranges for event-driven sentence" {
  let text = "WHEN a score is below the floor, the gate SHALL fail."
  let req = @ears.parse(text)
  let roles = req.role_ranges()
  @expect.expect_all(s => {
    s.expect(roles.feature()).to_equal(None)
    s.expect(roles.preconditions()).to_equal([])
    s
    .expect(roles.trigger().map(r => slice_role(text, r)))
    .to_equal(Some("WHEN a score is below the floor"))
    s.expect(slice_role(text, roles.system())).to_equal("the gate")
    s.expect(slice_role(text, roles.modal())).to_equal("SHALL")
    s.expect(slice_role(text, roles.response())).to_equal("fail.")
    s.expect(roles.spans().length()).to_equal(4)
  })
}

///|
test "role ranges for pronoun subject resolved in block" {
  let block = "The store SHALL list files. It SHALL sort them by path."
  let pronoun_lex = @ears.Lexicon(pronouns=[@ears.Word("it")])
  let spec = @ears.parse_block(block, dialects=[pronoun_lex])
  @expect.expect(spec.requirements().length()).to_equal(2)
  let second = spec.requirements()[1]
  let roles = second.role_ranges()
  @expect.expect_all(s => {
    s.expect(slice_role(block, roles.system())).to_equal("It")
    s.expect(second.requirement().resolved_system()).to_equal(Some("store"))
    s.expect(second.requirement().system()).to_equal(Some("store"))
    s.expect(slice_role(block, roles.modal())).to_equal("SHALL")
    s.expect(slice_role(block, roles.response())).to_equal("sort them by path.")
  })
}

///|
test "role ranges preserve line breaks and multiple spaces in a clause" {
  let text = "WHEN a score\n  is below  the floor, the gate SHALL fail."
  let req = @ears.parse(text)
  let roles = req.role_ranges()
  @expect.expect_all(s => {
    s
    .expect(roles.trigger().map(r => slice_role(text, r)))
    .to_equal(Some("WHEN a score\n  is below  the floor"))
    s.expect(slice_role(text, roles.system())).to_equal("the gate")
    s.expect(slice_role(text, roles.modal())).to_equal("SHALL")
    s.expect(slice_role(text, roles.response())).to_equal("fail.")
  })
}

///|
test "role ranges for complex sentence with feature, preconditions, unwanted trigger, and negated modal" {
  let text = "WHERE caching is enabled, WHILE online, WHILE synced, IF the cache misses, THEN Mission Control SHALL NOT crash."
  let lex = @ears.Lexicon(systems=[@ears.Phrase("Mission Control")])
  let req = @ears.parse(text, dialects=[lex])
  let roles = req.role_ranges()
  @expect.expect_all(s => {
    s
    .expect(roles.feature().map(r => slice_role(text, r)))
    .to_equal(Some("WHERE caching is enabled"))
    s
    .expect(roles.preconditions().map(r => slice_role(text, r)))
    .to_equal(["WHILE online", "WHILE synced"])
    s
    .expect(roles.trigger().map(r => slice_role(text, r)))
    .to_equal(Some("IF the cache misses"))
    s.expect(slice_role(text, roles.system())).to_equal("Mission Control")
    s.expect(slice_role(text, roles.modal())).to_equal("SHALL NOT")
    s.expect(slice_role(text, roles.response())).to_equal("crash.")
  })
}

///|
test "RoleRange constructor rejects negative offsets and inverted bounds" {
  let neg : Result[@ears.RoleRange, @ears.RoleRangeError] = Ok(
    @ears.RoleRange(start=-1, end=2),
  ) catch {
    e => Err(e)
  }
  let inv : Result[@ears.RoleRange, @ears.RoleRangeError] = Ok(
    @ears.RoleRange(start=5, end=3),
  ) catch {
    e => Err(e)
  }
  let ok = @ears.RoleRange(start=2, end=5)
  @expect.expect_all(s => {
    s
    .expect(neg)
    .to_equal(Err(@ears.RoleRangeError::NegativeOffset(start=-1, end=2)))
    s
    .expect(inv)
    .to_equal(Err(@ears.RoleRangeError::EndBeforeStart(start=5, end=3)))
    s.expect(ok.start()).to_equal(2)
    s.expect(ok.end()).to_equal(5)
  })
}
