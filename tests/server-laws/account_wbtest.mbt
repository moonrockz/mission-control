///|
test "law: REST and the GitHub CLI identify the same exact decimal subject" {
  @expect.for_all(
    (n : UInt64) => {
      let id = if n == 0UL { "1" } else { n.to_string() }
      let rest = @core.github_rest_user("{\"id\":\{id},\"login\":\"sam\"}")
      let cli = @core.github_user("{\"login\":\"sam\",\"id\":\"\{id}\"}")
      @expect.expect_all(s => {
        s.expect(rest).to_equal(cli)
        s.expect(rest.id).to_equal(id)
      })
    },
    count=256,
    max_size=64,
    max_shrinks=100,
    seed=12502UL,
  )
}

///|
test "law: a GitHub ID identifies the same subject across local Accounts without sharing a link" {
  @expect.for_all(
    (n : UInt32) => {
      let a = @app.AccountId("a".repeat(64))
      let b = @app.AccountId("b".repeat(64))
      let person : @app.Party = {
        kind: Individual,
        name: "Sam",
        identifier: None,
      }
      let identity : @app.GitHubIdentity = {
        id: "1" + n.to_string(),
        login: "sam",
      }
      let subject = @app.GitHubUserId(identity.id)
      let link : @app.IdentityLink = { person, identity, }
      let first = @core.link_personal_identity(
        @app.SetupData::empty(),
        LinkNew(link),
        identity,
      )
      let second = @core.link_personal_identity(
        @app.SetupData::empty(),
        LinkNew(link),
        identity,
      )
      let renamed = { ..identity, login: "new-login", }
      let updated = @core.link_personal_identity(
        first,
        ConfirmExisting(link),
        renamed,
      )
      let removed = @core.apply_setup(updated, Unlink(renamed))
      let duplicate = {
        ..first,
        account: Some({ person: Some(person), identities: [identity, renamed], }),
      }
      let accepted = (Some(@core.parse_setup(duplicate)) catch { _ => None })
        is Some(_)
      @expect.expect_all(s => {
        s.expect((a, subject) == (b, subject)).to_equal(false)
        s.expect(updated.account.unwrap().identities).to_equal([renamed])
        s.expect(removed.account.unwrap().identities.length()).to_equal(0)
        s.expect(removed.records).to_equal(first.records)
        s.expect(second.account.unwrap().identities).to_equal([identity])
        s.expect(accepted).to_equal(false)
      })
    },
    count=128,
    max_size=32,
    max_shrinks=100,
    seed=12501UL,
  )
}
