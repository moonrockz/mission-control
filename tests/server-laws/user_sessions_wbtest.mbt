// The law of the user sessions (task 3.1 of `add-account-sign-in`). Random
// histories of several clients run against the store and against a model that
// only keeps the facts of each sign-in. After each step the two must agree on
// who still has access.

///|
let session_clients : Int32 = 3

///|
/// What the model knows of one sign-in. The number in the array is its
/// session ID.
priv struct SignedIn {
  client : Int32
  key : @accounts.MethodKey
  account : @app.AccountId
  opened : Int64
  mut used : Int64
  mut ended : Bool
}

///|
fn session_run() -> @accounts.ServerRunId raise {
  @accounts.ServerRunId(hex(7))
}

///|
/// The owner with a password and a GitHub user, and a second user.
fn two_users() -> @accounts.Instance raise {
  let now = @app.UnixMillis(0L)
  let mut instance = @accounts.Instance::shared(
    @accounts.InstanceId(hex(1)),
    law_owner,
    law_keys[0],
    PasswordOrGitHub,
  ).issue_invitation(
    law_owner,
    @accounts.InvitationId(hex(2)),
    {
      digest: @accounts.InvitationDigest(hex(2)),
      key: law_keys[1],
      individual: None,
      expires: @app.UnixMillis(1L),
    },
    now~,
  )
  instance = instance.accept_invitation(
    @accounts.InvitationDigest(hex(2)),
    law_keys[1],
    @app.AccountId(hex(2)),
    None,
    now~,
  )
  for change in ([Link, EnableSignIn] : Array[@accounts.MethodChange]) {
    instance = instance.commit_method(
      instance.review_method(law_owner, law_keys[2], change, now~),
      caller=law_owner,
      now~,
    )
  }
  instance
}

///|
/// The time of the next step: short waits, sometimes one near a limit, and
/// sometimes a clock that moves back.
fn next_time(now : Int64, code : UInt32) -> Int64 {
  let amount = (code / 64U % 1000U).to_int64()
  let next = match code / 65536U % 12U {
    0U => now + 1_800_000L - 1L + amount % 2L
    1U => now + 43_200_000L
    2U => now - amount * 60L
    3U => now - 60_001L - amount * 10_000L
    _ => now + amount * 1_000L
  }
  next.max(0L)
}

///|
test "law: a session gives access until its client, its records or its clock ends it" {
  let alive = Ref(0)
  let by_time = Ref(0)
  let by_records = Ref(0)
  let switched = Ref(0)
  @expect.for_all(
    (history : History) => {
      let History(codes) = history
      let server = session_run()
      let faults : Array[String] = []
      let model : Array[SignedIn] = []
      let mut instance = two_users()
      let mut store = @accounts.UserSessions()
      let mut time = 10_000_000L
      let mut latest = time
      for code in codes {
        time = next_time(time, code)
        let now = @app.UnixMillis(time)
        let back = time < latest - 60_000L
        latest = if back { time } else { latest.max(time) }
        // The clients that the store must name, so that the server can stop
        // what they receive.
        let gone : Array[Int32] = []
        let named : Array[@accounts.ClientId] = []
        for s in model {
          if !s.ended &&
            (
              back ||
              time - s.used >= 1_800_000L ||
              time - s.opened >= 43_200_000L
            ) {
            s.ended = true
            by_time.val += 1
            gone.push(s.client)
          }
        }
        let client = (code / 8U % session_clients.reinterpret_as_uint()).reinterpret_as_int()
        let key = law_keys[(code / 32U % 3U).reinterpret_as_int()]
        match code % 8U {
          0U | 1U | 2U => {
            let session = instance.sign_in(
              instance.begin_sign_in(@accounts.ClientId(hex(client + 1))),
              key,
              @accounts.UserSessionId(hex(model.length())),
              server~,
            )
            let (opened, ended) = store.open(session, now~)
            store = opened
            named.append(ended.iter().to_array())
            gone.retain(c => c != client)
            let account = if key == law_keys[1] {
              @app.AccountId(hex(2))
            } else {
              law_owner
            }
            for s in model {
              if s.client == client && !s.ended {
                s.ended = true
                if s.account != account {
                  switched.val += 1
                }
              }
            }
            model.push({
              client,
              key,
              account,
              opened: time,
              used: time,
              ended: false,
            })
          }
          3U => {
            store = store.sign_out(@accounts.ClientId(hex(client + 1)))
            gone.retain(c => c != client)
            for s in model {
              if s.client == client {
                s.ended = true
              }
            }
          }
          4U if code / 512U % 3U == 0U => {
            let who = if key == law_keys[1] {
              @app.AccountId(hex(2))
            } else {
              law_owner
            }
            instance = instance.commit_method(
              instance.review_method(who, key, Replace, now~),
              caller=who,
              now~,
            )
            for s in model {
              if s.key == key && !s.ended {
                s.ended = true
                by_records.val += 1
                gone.push(s.client)
              }
            }
          }
          5U if code / 512U % 8U == 0U => {
            instance = instance.commit_access(
              instance.review_access(law_owner, Shared(PasswordOrGitHub), now~),
              caller=law_owner,
              now~,
            )
            for s in model {
              if !s.ended {
                s.ended = true
                by_records.val += 1
                gone.push(s.client)
              }
            }
          }
          _ => ()
        }
        // The server settles the store before each use.
        let (settled, ended) = store.settle(instance, now~)
        store = settled
        named.append(ended.iter().to_array())
        if named.length() != gone.length() ||
          !gone
          .iter()
          .all(c => named.contains(try! @accounts.ClientId(hex(c + 1)))) {
          faults.push("the store named the wrong clients")
        }
        let person = code / 2048U % 3U == 0U
        for i, s in model {
          let by : @accounts.SessionUse = if person && s.client == client {
            Person
          } else {
            Background
          }
          let reply = Some(
            store.caller(
              instance,
              @accounts.UserSessionId(hex(i)),
              client=@accounts.ClientId(hex(s.client + 1)),
              server~,
              by~,
              now~,
            ),
          ) catch {
            _ => None
          }
          match reply {
            Some((next, account)) => {
              store = next
              alive.val += 1
              if s.ended {
                faults.push("an ended session gave access")
              }
              if account != s.account {
                faults.push("a session gave a different Account")
              }
              if by is Person {
                s.used = s.used.max(time)
              }
            }
            None => if !s.ended { faults.push("a live session was refused") }
          }
        }
      }
      @expect.expect(faults).to_equal([])
    },
    count=300,
    max_size=80,
    max_shrinks=200,
    seed=31011UL,
  )
  @expect.expect_all(s => {
    s.expect(alive.val > 2000).to_equal(true)
    s.expect(by_time.val > 500).to_equal(true)
    s.expect(by_records.val > 200).to_equal(true)
    s.expect(switched.val > 100).to_equal(true)
  })
}
