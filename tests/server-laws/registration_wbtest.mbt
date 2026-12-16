// The law of registration (task 4.3 of `add-account-sign-in`). Registrations
// that started at any earlier state race with invitations, with changes of
// methods and policies, and with changes of the registration itself.

///|
/// A state with the number of changes of the registration and of the Accounts
/// that registered.
priv struct Open {
  moment : Moment
  changes : Int32
  registered : Int32
}

///|
fn attempt_at(instance : @accounts.Instance) -> @accounts.SignInAttempt raise {
  instance.begin_sign_in(@accounts.ClientId(hex(9)))
}

///|
test "law: a registration gives one new Account for a free method, and only while the records of its start are current" {
  let created = Ref(0)
  let outdated = Ref(0)
  let taken = Ref(0)
  @expect.for_all(
    (history : History) => {
      let History(codes) = history
      let states : Array[Open] = [
        { moment: initial(1), changes: 0, registered: 0, },
      ]
      let faults : Array[String] = []
      for i, code in codes {
        let latest = states[states.length() - 1]
        let back = (code / 65536U % 4U).reinterpret_as_int()
        let seen = states[(states.length() - 1 - back).max(0)]
        let step = i + 1
        let now = @app.UnixMillis(clock(code, step))
        let key = law_keys[(code / 16U % 5U).reinterpret_as_int()]
        let before = latest.moment.instance
        match code / 1048576U % 4U {
          0U => {
            let next : @accounts.Registration = {
              password: code / 256U % 4U != 0U,
              github: match code / 1024U % 4U {
                0U => []
                1U => [@app.GitHubUserId("7")]
                _ =>
                  [
                    @app.GitHubUserId("7"),
                    @app.GitHubUserId("9007199254740992"),
                  ]
              },
            }
            let instance = before.commit_registration(
              before.review_registration(law_owner, next, now~),
              caller=law_owner,
              now~,
            )
            if instance.registration() != next {
              faults.push("the registration is not what was reviewed")
            }
            states.push({
              ..latest,
              moment: { ..latest.moment, instance, },
              changes: latest.changes + 1,
            })
          }
          1U | 2U => {
            let account = @app.AccountId(hex(500 + step))
            let holders = before
              .accounts()
              .filter(a => a.methods.iter().any(m => m.key == key))
            let next = Some(
              before.register(
                attempt_at(seen.moment.instance),
                key,
                account,
                now~,
              ),
            ) catch {
              @accounts.RegistrationClosed => None
              _ => {
                faults.push("a refusal names its reason")
                None
              }
            }
            let current = seen.changes == latest.changes &&
              seen.moment.policies == latest.moment.policies &&
              seen.moment.changes(key) == latest.moment.changes(key)
            let open = match key {
              Password(_) => before.registration().password
              GitHub(id) => before.registration().github.contains(id)
            }
            guard next is Some(instance) else {
              if !current {
                outdated.val += 1
              }
              if !holders.is_empty() {
                taken.val += 1
              }
              // Only an invitation can also hold the method.
              if current &&
                open &&
                permits(before.access(), key) &&
                holders.is_empty() &&
                !before
                .invitations()
                .iter()
                .any(v => v.state is Offered && v.offer.key == key) {
                faults.push("a permitted registration was refused")
              }
              continue
            }
            created.val += 1
            if !current || !open || !permits(before.access(), key) {
              faults.push("a closed registration gave an Account")
            }
            if !holders.is_empty() {
              faults.push("a registration took a method")
            }
            if instance.accounts().length() != before.accounts().length() + 1 ||
              before.accounts().any(a => instance.account(a.id) != Some(a)) {
              faults.push("a registration changed another Account")
            }
            if instance.account(account)
              is Some({ individual: None, methods: [m], .. }) &&
              m.sign_in &&
              m.key == key {
              ()
            } else {
              faults.push("a new Account has more or less than its method")
            }
            if @accounts.Instance::restore(instance.records()) != instance {
              faults.push("a restart changed the records")
            }
            states.push({
              ..latest,
              moment: latest.moment.after_key(instance, key),
              registered: latest.registered + 1,
            })
          }
          _ => {
            let (moment, outcome, _) = run_step(
              seen.moment,
              latest.moment,
              code,
              step,
            )
            if outcome is Committed {
              states.push({ ..latest, moment, })
            }
          }
        }
      }
      let end = states[states.length() - 1]
      let invited = end.moment.instance
        .invitations()
        .filter(v => v.state is Accepted(_))
        .length()
      if end.moment.instance.accounts().length() != invited + end.registered + 1 {
        faults.push("an Account has no origin")
      }
      @expect.expect(faults).to_equal([])
    },
    count=300,
    max_size=80,
    max_shrinks=200,
    seed=43011UL,
  )
  @expect.expect_all(s => {
    s.expect(created.val > 100).to_equal(true)
    s.expect(outdated.val > 300).to_equal(true)
    s.expect(taken.val > 300).to_equal(true)
  })
}
