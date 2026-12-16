///|
test "law: a GitHub review checks the selected subject, Account, relationships and method" {
  @expect.for_all(
    (n : UInt32) => {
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
      let rev = @core.GitHubLinkRevision(subject, 0)
      let owner = Some(@app.AccountId("a".repeat(64)))
      let link : @app.IdentityLink = { person, identity, }
      let proof = @core.GitHubLinkEvidence::Verified(
        Device(Temporary),
        identity,
      )
      let empty = @app.SetupData::empty()
      let create = @core.GitHubReview::prepare(
        empty,
        owner,
        rev,
        LinkNew(link),
        proof,
      )
      let data = create.confirm(empty, owner, rev, proof)
      let update = @core.GitHubReview::prepare(
        data,
        owner,
        rev,
        ConfirmExisting(link),
        proof,
      )
      let remove = @core.GitHubReview::prepare(
        data,
        owner,
        rev,
        Unlink(identity),
        Disconnect,
      )
      let absent = remove.confirm(data, owner, rev, Disconnect)
      let reattach = @core.GitHubReview::prepare(
        absent,
        owner,
        rev,
        ConfirmExisting(link),
        proof,
      )
      let recreated = reattach.confirm(absent, owner, rev, proof)
      let newer = @core.GitHubLinkRevision(subject, 2)
      let team : @app.Party = {
        kind: Team,
        name: "Platform",
        identifier: None,
      }
      let changed = @core.apply_setup(
        data,
        Record({ party: person, relation: Some(MemberOf(team)), }),
      )
      let unrelated = @core.apply_setup(
        data,
        Record({ party: team, relation: None, }),
      )
      let merged = update.confirm(unrelated, owner, rev, proof)
      let other = Some(@app.AccountId("b".repeat(64)))
      let renamed = { ..identity, login: "sam-new", }
      let refreshed = update.confirm(
        data,
        owner,
        rev,
        Verified(Device(Temporary), renamed),
      )
      let refused = [
          (create, data, owner, rev, proof),
          (update, recreated, owner, newer, proof),
          (
            remove,
            recreated,
            owner,
            newer,
            @core.GitHubLinkEvidence::Disconnect,
          ),
          (reattach, absent, owner, newer, proof),
          (update, changed, owner, rev, proof),
          (remove, changed, owner, rev, Disconnect),
          (update, data, other, rev, proof),
          (update, data, owner, rev, Verified(Device(Remember), identity)),
          (
            update,
            data,
            owner,
            rev,
            Verified(PersonalToken(Temporary), identity),
          ),
          (update, data, owner, rev, Verified(GitHubCli, identity)),
          (
            update,
            data,
            owner,
            rev,
            Verified(Device(Temporary), { ..identity, id: "2", }),
          ),
          (remove, data, owner, rev, proof),
        ]
        .iter()
        .all(row => {
          let (review, state, account, revision, evidence) = row
          (Some(review.confirm(state, account, revision, evidence)) catch {
            _ => None
          })
          is None
        })
      @expect.expect_all(s => {
        s.expect(recreated).to_equal(data)
        s.expect(merged).to_equal(unrelated)
        s.expect(refreshed.account.unwrap().identities).to_equal([renamed])
        s.expect(refused).to_equal(true)
      })
    },
    count=128,
    max_size=32,
    max_shrinks=100,
    seed=12503UL,
  )
}
