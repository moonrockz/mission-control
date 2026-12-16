// Laws of the private account records under concurrent changes (task 1.1 of
// `add-account-sign-in`). Each run commits reviews that clients prepared from
// any earlier state, as two clients with one writer lock do. A model that only
// counts the committed changes says which reviews are still current.

///|
fn hex(n : Int32) -> String {
  n.to_string(radix=16).pad_start(64, '0')
}

///|
/// Small key and person spaces make collisions frequent.
let law_keys : ReadOnlyArray[@accounts.MethodKey] = [
  Password(try! @accounts.LocalLogin("sam")),
  Password(try! @accounts.LocalLogin("lee")),
  GitHub(try! @app.GitHubUserId("7")),
  GitHub(try! @app.GitHubUserId("9007199254740993")),
  GitHub(try! @app.GitHubUserId("9007199254740992")),
]

///|
let law_owner : @app.AccountId = try! @app.AccountId(hex(1))

///|
let law_changes : ReadOnlyArray[@accounts.MethodChange] = [
  Link,
  EnableSignIn,
  DisableSignIn,
  Replace,
  Remove,
]

///|
/// The committed state with the number of commits of each key and of the
/// policy. It repeats no rule of the records.
priv struct Moment {
  instance : @accounts.Instance
  keys : Map[@accounts.MethodKey, Int32]
  policies : Int32
}

///|
priv enum Outcome {
  Committed
  Stale
  Other
}

///|
fn initial(id : Int32) -> Moment raise {
  {
    instance: @accounts.Instance::shared(
      @accounts.InstanceId(hex(id)),
      law_owner,
      law_keys[0],
      PasswordOrGitHub,
    ),
    keys: Map([]),
    policies: 0,
  }
}

///|
fn Moment::changes(self : Moment, key : @accounts.MethodKey) -> Int32 {
  self.keys.get(key).unwrap_or(0)
}

///|
fn Moment::after_key(
  self : Moment,
  instance : @accounts.Instance,
  key : @accounts.MethodKey,
) -> Moment {
  let keys = self.keys.copy()
  keys[key] = self.changes(key) + 1
  { ..self, instance, keys, }
}

///|
fn permits(
  access : @accounts.InstanceAccess,
  key : @accounts.MethodKey,
) -> Bool {
  match access {
    PersonalLaunch
    | Shared(PasswordOrGitHub)
    | PersonalSignIn(PasswordOrGitHub) => true
    Shared(PasswordOnly) | PersonalSignIn(PasswordOnly) => key is Password(_)
    Shared(GitHubOnly) | PersonalSignIn(GitHubOnly) => key is GitHub(_)
  }
}

///|
/// The invariants that a user relies on, read only from the public views. One
/// map holds each method once, so two Accounts cannot show the same method.
fn broken_rule(instance : @accounts.Instance) -> String? {
  let keys : Array[@accounts.MethodKey] = []
  let people : Array[@accounts.IndividualId] = []
  for account in instance.accounts() {
    for m in account.methods {
      keys.push(m.key)
    }
    if account.individual is Some(person) {
      if people.contains(person.id) {
        return Some("an Individual has two Accounts")
      }
      people.push(person.id)
    }
    guard instance.access() is PersonalLaunch ||
      account.methods
      .iter()
      .any(m => m.sign_in && permits(instance.access(), m.key)) else {
      return Some("an Account has no way in")
    }
  }
  let mut accepted = 0
  for i in instance.invitations() {
    if i.state is Accepted(id) {
      accepted += 1
      guard instance.account(id) is Some(_) else {
        return Some("a spent invitation has no Account")
      }
    }
    if i.state is Offered {
      if keys.contains(i.offer.key) {
        return Some("an offered method is not free")
      }
      keys.push(i.offer.key)
      if i.offer.individual is Some(person) {
        if people.contains(person.id) {
          return Some("an offered Individual is not free")
        }
        people.push(person.id)
      }
    }
  }
  if instance.accounts().length() != accepted + 1 {
    return Some("an invitation gave no Account or more than one")
  }
  None
}

///|
/// The clock of a step. It moves forward, and sometimes it jumps back.
fn clock(code : UInt32, step : Int32) -> Int64 {
  let back = (code / 262144U % 16U).reinterpret_as_int()
  (step - back).max(0).to_int64()
}

///|
/// Run one operation that a client prepared from `seen` against `latest`.
/// `step` makes new identifiers.
fn run_step(
  seen : Moment,
  latest : Moment,
  code : UInt32,
  step : Int32,
) -> (Moment, Outcome, @app.AccountId?) raise {
  let now = @app.UnixMillis(clock(code, step))
  let pick = (n : UInt32, bound : Int32) => {
    (n % bound.reinterpret_as_uint()).reinterpret_as_int()
  }
  let key = law_keys[pick(code / 16U, law_keys.length())]
  let people = seen.instance.accounts()
  let who = people[pick(code / 128U, people.length())].id
  match code % 16U {
    0U | 1U => {
      let methods : @accounts.PermittedMethods = match pick(code / 16U, 3) {
        0 => PasswordOnly
        1 => GitHubOnly
        _ => PasswordOrGitHub
      }
      let review = seen.instance.review_access(law_owner, Shared(methods), now~) catch {
        _ => return (latest, Other, None)
      }
      try latest.instance.commit_access(review, caller=law_owner, now~) catch {
        StaleReview => (latest, Stale, None)
        _ => (latest, Other, None)
      } noraise {
        instance =>
          (
            { ..latest, instance, policies: latest.policies + 1, },
            Committed,
            None,
          )
      }
    }
    2U | 3U | 4U => {
      let person = pick(code / 1024U, 4)
      let individual : @accounts.IndividualVersion? = if person == 0 {
        None
      } else {
        Some({
          id: @accounts.IndividualId(hex(person)),
          revision: @accounts.IndividualRevision(1UL),
        })
      }
      let life = 1 + pick(code / 4096U, 12)
      let instance = latest.instance.issue_invitation(
        law_owner,
        @accounts.InvitationId(hex(step)),
        {
          digest: @accounts.InvitationDigest(hex(step)),
          key,
          individual,
          expires: @app.UnixMillis(clock(code, step) + life.to_int64()),
        },
        now~,
      ) catch {
        _ => return (latest, Other, None)
      }
      ({ ..latest, instance, }, Committed, None)
    }
    5U | 6U | 7U | 8U => {
      let offers = seen.instance.invitations()
      guard !offers.is_empty() else { return (latest, Other, None) }
      let i = offers[offers.length() - 1 - pick(code / 16U, offers.length())]
      if code % 16U == 8U && code / 1024U % 4U == 0U {
        let instance = latest.instance.withdraw_invitation(
          law_owner,
          i.id,
          now~,
        ) catch {
          _ => return (latest, Other, None)
        }
        return ({ ..latest, instance, }, Committed, None)
      }
      let account = @app.AccountId(hex(100 + step))
      let instance = latest.instance.accept_invitation(
        i.offer.digest,
        i.offer.key,
        account,
        i.offer.individual,
        now~,
      ) catch {
        _ => return (latest, Other, None)
      }
      (latest.after_key(instance, i.offer.key), Committed, Some(account))
    }
    _ => {
      let change = law_changes[pick(code / 1024U, law_changes.length())]
      let review = seen.instance.review_method(who, key, change, now~) catch {
        _ => return (latest, Other, None)
      }
      try latest.instance.commit_method(review, caller=who, now~) catch {
        StaleReview => (latest, Stale, None)
        _ => (latest, Other, None)
      } noraise {
        instance => (latest.after_key(instance, key), Committed, Some(who))
      }
    }
  }
}

///|
/// Codes that use the whole range. A default list of small numbers would
/// reach only a few operations.
#derive(Debug)
priv struct History(Array[UInt32])

///|
impl @quickcheck.Arbitrary for History with fn arbitrary(_, state) {
  let length = 20 + state.next_positive_int() % 60
  History(Array::makei(length, _ => state.next_uint()))
}

///|
impl @shrink.Shrink for History with fn shrink(self) {
  let History(codes) = self
  @shrink.Shrink::shrink(codes).map(c => History(c))
}

///|
let law_policies : ReadOnlyArray[@accounts.PermittedMethods] = [
  PasswordOnly,
  GitHubOnly,
  PasswordOrGitHub,
]

///|
/// Each state of a run, and the last state of a second instance that has an
/// equal history and a different identity.
fn twins(history : History) -> (Array[Moment], @accounts.Instance) raise {
  let History(codes) = history
  let moments = [initial(1)]
  let mut twin = initial(2)
  for i, code in codes {
    let latest = moments[moments.length() - 1]
    let (next, outcome, _) = run_step(latest, latest, code, i + 1)
    if outcome is Committed {
      moments.push(next)
      twin = run_step(twin, twin, code, i + 1).0
    }
  }
  (moments, twin.instance)
}

///|
test "law: every committed change keeps one Account for each method and one way in for each Account" {
  let committed = Ref(0)
  let stale = Ref(0)
  let users = Ref(0)
  let expired = Ref(0)
  @expect.for_all(
    (history : History) => {
      let History(codes) = history
      let moments = [initial(1)]
      let faults : Array[String] = []
      for i, code in codes {
        let latest = moments[moments.length() - 1]
        let back = (code / 65536U % 4U).reinterpret_as_int()
        let seen = moments[(moments.length() - 1 - back).max(0)]
        let (next, outcome, touched) = run_step(seen, latest, code, i + 1)
        if broken_rule(next.instance) is Some(fault) {
          faults.push(fault)
        }
        // A change of one Account gives every other Account the same view.
        for before in latest.instance.accounts() {
          if Some(before.id) != touched &&
            next.instance.account(before.id) != Some(before) {
            faults.push("another Account changed")
          }
        }
        // The store keeps every fact, and it accepts each state that a change
        // can give.
        let reopened = Some(
          @accounts.Instance::restore(next.instance.records()),
        ) catch {
          InconsistentRecords(_) => None
        }
        if reopened != Some(next.instance) {
          faults.push("a restart changed the records")
        }
        // A closed offer stays closed, also when the clock moves back.
        for before in latest.instance.invitations() {
          if !(before.state is Offered) &&
            !next.instance.invitations().contains(before) {
            faults.push("a closed invitation changed")
          }
        }
        match outcome {
          Committed => {
            committed.val += 1
            for i2 in next.instance.invitations() {
              if i2.state is Offered &&
                i2.offer.expires.to_int64() <= clock(code, i + 1) {
                faults.push("a saved change left an expired offer open")
              }
            }
            moments.push(next)
          }
          Stale => stale.val += 1
          Other => ()
        }
      }
      let end = moments[moments.length() - 1].instance
      users.val = users.val.max(end.accounts().length())
      expired.val += end.invitations().filter(i => i.state is Expired).length()
      @expect.expect(faults).to_equal([])
    },
    count=300,
    max_size=80,
    max_shrinks=200,
    seed=12511UL,
  )
  // The run must reach real changes, real races and several users.
  @expect.expect_all(s => {
    s.expect(committed.val > 1000).to_equal(true)
    s.expect(stale.val > 50).to_equal(true)
    s.expect(users.val >= 4).to_equal(true)
    s.expect(expired.val > 50).to_equal(true)
  })
}

///|
test "law: a review commits only when its method and the policy did not change" {
  let current = Ref(0)
  let outdated = Ref(0)
  @expect.for_all(
    (history : History) => {
      let (moments, twin) = twins(history)
      let latest = moments[moments.length() - 1]
      let now = @app.UnixMillis(1000L)
      let faults : Array[String] = []
      fn stale(run : () -> @accounts.Instance raise @accounts.ChangeError) {
        try run() catch {
          StaleReview => true
          _ => false
        } noraise {
          _ => false
        }
      }

      for seen in moments {
        for methods in law_policies {
          let review = seen.instance.review_access(
            law_owner,
            Shared(methods),
            now~,
          ) catch {
            _ => continue
          }
          if stale(() => {
              latest.instance.commit_access(review, caller=law_owner, now~)
            }) ==
            (seen.policies == latest.policies) {
            faults.push("a policy review disagrees with the committed changes")
          }
          if !stale(() => twin.commit_access(review, caller=law_owner, now~)) {
            faults.push("a policy review crossed to another instance")
          }
        }
        for account in seen.instance.accounts() {
          for key in law_keys {
            for change in law_changes {
              let review = seen.instance.review_method(
                account.id,
                key,
                change,
                now~,
              ) catch {
                _ => continue
              }
              let same = seen.changes(key) == latest.changes(key) &&
                seen.policies == latest.policies
              let refused_as_stale = stale(() => {
                latest.instance.commit_method(review, caller=account.id, now~)
              })
              if !stale(() => {
                  twin.commit_method(review, caller=account.id, now~)
                }) {
                faults.push("a review crossed to another instance")
              }
              for other in latest.instance.accounts() {
                if other.id != account.id &&
                  !stale(() => {
                    latest.instance.commit_method(review, caller=other.id, now~)
                  }) {
                  faults.push("a different user finished a review")
                }
              }
              if same {
                current.val += 1
              } else {
                outdated.val += 1
              }
              if refused_as_stale == same {
                faults.push("a review disagrees with the committed changes")
              }
            }
          }
        }
      }
      @expect.expect(faults).to_equal([])
    },
    count=60,
    max_size=80,
    max_shrinks=100,
    seed=12512UL,
  )
  @expect.expect_all(s => {
    s.expect(current.val > 100).to_equal(true)
    s.expect(outdated.val > 100).to_equal(true)
  })
}

///|
test "law: a session and an approval end with the first change of their method or policy" {
  let live = Ref(0)
  let ended = Ref(0)
  let client = @accounts.ClientId(hex(11))
  let server = @accounts.ServerRunId(hex(12))
  let id = @accounts.UserSessionId(hex(13))
  @expect.for_all(
    (history : History) => {
      let (moments, twin) = twins(history)
      let latest = moments[moments.length() - 1]
      let faults : Array[String] = []
      for seen in moments {
        let attempt = seen.instance.begin_sign_in(client)
        for account in seen.instance.accounts() {
          for m in account.methods {
            let usable = m.sign_in && permits(seen.instance.access(), m.key)
            let session = seen.instance.sign_in(attempt, m.key, id, server~) catch {
              SignInRefused => {
                if usable {
                  faults.push("an enabled method cannot sign in")
                }
                continue
              }
            }
            if !usable {
              faults.push("a method without permission signed in")
            }
            let same = seen.changes(m.key) == latest.changes(m.key) &&
              seen.policies == latest.policies
            let caller = Some(latest.instance.caller(session, client~, server~)) catch {
              SessionEnded => None
            }
            if caller != (if same { Some(account.id) } else { None }) {
              faults.push("a session disagrees with the committed changes")
            }
            let late = Some(
              latest.instance.sign_in(attempt, m.key, id, server~),
            ) catch {
              SignInRefused => None
            }
            if (late is Some(_)) != same {
              faults.push("an approval disagrees with the committed changes")
            }
            let crossed = Some(twin.caller(session, client~, server~)) catch {
              SessionEnded => None
            }
            if crossed is Some(_) {
              faults.push("a session crossed to another instance")
            }
            let foreign = Some(twin.sign_in(attempt, m.key, id, server~)) catch {
              SignInRefused => None
            }
            if foreign is Some(_) {
              faults.push("an approval crossed to another instance")
            }
            if same {
              live.val += 1
            } else {
              ended.val += 1
            }
          }
        }
      }
      @expect.expect(faults).to_equal([])
    },
    count=120,
    max_size=80,
    max_shrinks=100,
    seed=12513UL,
  )
  @expect.expect_all(s => {
    s.expect(live.val > 100).to_equal(true)
    s.expect(ended.val > 100).to_equal(true)
  })
}
