///|
let minutes : Int64 = 60_000L

///|
fn run_of(c : Char) -> @accounts.ServerRunId raise {
  @accounts.ServerRunId(digest(c))
}

///|
fn client_of(c : Char) -> @accounts.ClientId raise {
  @accounts.ClientId(digest(c))
}

///|
fn session_id(c : Char) -> @accounts.UserSessionId raise {
  @accounts.UserSessionId(digest(c))
}

///|
/// The session that a proven method of the shared instance gives.
fn signed_in(
  instance : @accounts.Instance,
  key : @accounts.MethodKey,
  id : Char,
  client : Char,
) -> @accounts.UserSession raise {
  instance.sign_in(
    instance.begin_sign_in(client_of(client)),
    key,
    session_id(id),
    server=run_of('3'),
  )
}

///|
/// The store after the call and the Account, or `None` for an ended session.
fn call(
  store : @accounts.UserSessions,
  instance : @accounts.Instance,
  id : Char,
  ms : Int64,
  client~ : Char = '2',
  server~ : Char = '3',
  by~ : @accounts.SessionUse = Background,
) -> (@accounts.UserSessions, @app.AccountId)? raise {
  Some(
    store.caller(
      instance,
      session_id(id),
      client=client_of(client),
      server=run_of(server),
      by~,
      now=at(ms),
    ),
  ) catch {
    @accounts.SessionEnded => None
    err => raise err
  }
}

///|
test "an idle session ends, and only a person keeps it alive" {
  let instance = shared()
  let start = @accounts.UserSessions().open(
    signed_in(instance, password("sam"), 'c', '2'),
    now=at(0L),
  )
  let (polled, _) = call(start, instance, 'c', 29L * minutes).unwrap()
  let (used, who) = call(start, instance, 'c', 29L * minutes, by=Person).unwrap()
  @expect.expect_all(s => {
    s.expect(who).to_equal(try! account(sam))
    s
    .expect((try! call(polled, instance, 'c', 30L * minutes)) is None)
    .to_equal(true)
    s
    .expect((try! call(polled, instance, 'c', 30L * minutes - 1L)) is Some(_))
    .to_equal(true)
    s
    .expect((try! call(used, instance, 'c', 59L * minutes - 1L)) is Some(_))
    .to_equal(true)
    s
    .expect((try! call(used, instance, 'c', 59L * minutes)) is None)
    .to_equal(true)
  })
}

///|
test "an active session ends 12 hours after the proof" {
  let instance = shared()
  let mut store = @accounts.UserSessions().open(
    signed_in(instance, password("sam"), 'c', '2'),
    now=at(0L),
  )
  for minute = 20L; minute < 720L; minute = minute + 20L {
    store = call(store, instance, 'c', minute * minutes, by=Person).unwrap().0
  }
  let end = 720L * minutes
  @expect.expect_all(s => {
    s
    .expect((try! call(store, instance, 'c', end - 1L, by=Person)) is Some(_))
    .to_equal(true)
    s
    .expect((try! call(store, instance, 'c', end, by=Person)) is None)
    .to_equal(true)
    s
    .expect(store.settle(instance, now=try! at(end)).1)
    .to_equal([try! client_of('2')])
  })
}

///|
test "a trusted launch has no time limit and ends when the owner requires sign-in" {
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  let store = @accounts.UserSessions().open(
    personal.open_launch(client_of('2'), session_id('c'), server=run_of('3')),
    now=at(0L),
  )
  let ready = changed(personal, account(sam), password("sam"), [
    Link,
    EnableSignIn,
  ])
  let explicit = ready.commit_access(
    ready.review_access(account(sam), PersonalSignIn(PasswordOnly), now=at(0L)),
    caller=account(sam),
    now=at(0L),
  )
  let late = 9_000L * minutes
  @expect.expect_all(s => {
    s.expect((try! call(store, ready, 'c', late)) is Some(_)).to_equal(true)
    s.expect(store.settle(ready, now=try! at(late)).1).to_equal([])
    s.expect((try! call(store, explicit, 'c', late)) is None).to_equal(true)
    s
    .expect(store.settle(explicit, now=try! at(late)).1)
    .to_equal([try! client_of('2')])
  })
}

///|
fn who(
  store : @accounts.UserSessions,
  id : Char,
  client~ : Char = '2',
  server~ : Char = '3',
) -> @app.AccountId? raise {
  call(store, with_lee(), id, 2L, client~, server~).map(r => r.1)
}

///|
test "the delayed work of one user cannot continue as the next user of the client" {
  let instance = with_lee()
  let sams = @accounts.UserSessions()
    .open(signed_in(instance, password("sam"), 'c', '2'), now=at(0L))
    .open(signed_in(instance, password("sam"), 'd', '4'), now=at(0L))
  let lees = sams.open(signed_in(instance, github("7"), 'e', '2'), now=at(1L))
  let left = lees.sign_out(client_of('2'))
  @expect.expect_all(s => {
    s.expect(try! who(sams, 'c')).to_equal(Some(try! account(sam)))
    s.expect(try! who(lees, 'c')).to_equal(None)
    s.expect(try! who(lees, 'e')).to_equal(Some(try! account(lee)))
    // A different client, a server that started again and an unknown session.
    s.expect(try! who(lees, 'e', client='4')).to_equal(None)
    s.expect(try! who(lees, 'e', server='5')).to_equal(None)
    s.expect(try! who(lees, 'f')).to_equal(None)
    s.expect(try! who(left, 'e')).to_equal(None)
    // Sam stays signed in on the other client.
    s.expect(try! who(left, 'd', client='4')).to_equal(Some(try! account(sam)))
  })
}

///|
test "a clock that moves back far ends a sign-in and a small correction does not" {
  let instance = shared()
  let start = @accounts.UserSessions().open(
    signed_in(instance, password("sam"), 'c', '2'),
    now=at(100L * minutes),
  )
  // A poll also tells the store the time.
  let (seen, _) = call(start, instance, 'c', 110L * minutes).unwrap()
  @expect.expect_all(s => {
    s
    .expect((try! call(seen, instance, 'c', 109L * minutes)) is Some(_))
    .to_equal(true)
    s
    .expect((try! call(seen, instance, 'c', 109L * minutes - 1L)) is None)
    .to_equal(true)
    s
    .expect(seen.settle(instance, now=try! at(0L)).1)
    .to_equal([try! client_of('2')])
  })
}
