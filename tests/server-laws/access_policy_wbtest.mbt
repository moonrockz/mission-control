// The law of the first policy (tasks 3.2 and 3.3 of `add-account-sign-in`).
// It decides each kind of permission for each user against each Account, over
// instances that random invitations and method changes made.

///|
test "law: a user of a shared instance reaches only their own Account and their own grants" {
  let own = Ref(0)
  let peer = Ref(0)
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  @expect.for_all(
    (history : History) => {
      let (moments, _) = twins(history)
      let instance = moments[moments.length() - 1].instance
      let policy = @access.InstancePolicy(instance, [project])
      let faults : Array[String] = []
      let now = @app.UnixMillis(5_000L)
      for user in instance.accounts() {
        let allowed = (need : @access.Need) => {
          try policy.decide(user.id, need, now~).allowed() catch {
            _ => {
              faults.push("a decision failed")
              false
            }
          } noraise {
            answer => answer
          }
        }
        for target in instance.accounts() {
          let same = target.id == user.id
          if same {
            own.val += 1
          } else {
            peer.val += 1
          }
          if allowed(UseAccount(target.id)) != same {
            faults.push("an Account was open to the wrong user")
          }
        }
        let manages = user.id == instance.owner()
        if allowed(ManageInvitations) != manages ||
          allowed(ManageRegistration) != manages {
          faults.push("a user manages the instance without a grant")
        }
        if !allowed(Visit) ||
          allowed(Operate) ||
          allowed(UseProject(project, ReadOnly)) {
          faults.push("a user has more or less than self-service")
        }
      }
      @expect.expect(faults).to_equal([])
    },
    count=200,
    max_size=80,
    max_shrinks=200,
    seed=32011UL,
  )
  @expect.expect_all(s => {
    s.expect(own.val > 300).to_equal(true)
    s.expect(peer.val > 300).to_equal(true)
  })
}
