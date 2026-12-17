///|
fn test_read_plan(
  lists : ReadOnlyArray[@app.GitHubList],
  credential : @app.GitHubReadMethod,
) -> @app.GitHubReadPlan raise {
  @app.GitHubReadPlan("11", "org/demo", lists, credential)
}

///|
async fn Site::prepare_test_reads(
  self : Site,
  plan : @app.GitHubReadPlan,
  clock : Ref[Int64],
) -> String {
  let handle = self.test_start()
  let body = @app.GitHubIntent::PrepareReads(plan).body()
  if plan.credential is Pat && body is Object(fields) {
    fields["token"] = "synthetic-pat"
  }
  let mut reply = self.account_test_call(body, handle~)
  if plan.credential is Device {
    assert_true(
      @json.parse(@utf8.decode(reply.body)) is { "state": "pending", .. },
    )
    clock.val += 5000L
    reply = self.account_test_call({ "operation": "poll" }, handle~)
  }
  guard @app.GitHubAnswer::parse(assert_private_github_reply(reply))
    is ReadReview(id, verified) else {
    fail("No review")
  }
  assert_eq(id.id, "11")
  assert_eq(verified, plan)
  handle
}

///|
async test "Repository reads cover every selection with a protected token, device and saved credential" {
  with_case(async fn(case) {
    let original = case.store_site(TestGitHubStore())
    ignore(original.store_confirm(original.store_review()))
    let path = case.app.folder.file("setup.json")
    let before = @fs.read_file(path).text()
    let clock = Ref(0L)
    let calls : Array[@app.GitHubList] = []
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      match wire {
        Challenge => (200, example_challenge)
        Exchange(_) => (200, example_approval)
        AuthenticatedUser(_) => (200, b"{\"id\":11,\"login\":\"sam\"}")
        ReadList(_, repo, list) => {
          assert_eq(repo.to_string(), "org/demo")
          assert_eq(wire.path(), "/graphql")
          assert_eq(wire.origin(), "https://api.github.com")
          let body = wire.form().unwrap()
          assert_true(body.contains("followRenames:false"))
          assert_true(body.contains("(first:1){nodes{id}}"))
          assert_false(body.contains("synthetic"))
          assert_eq(body.contains("issues("), list is Issues)
          assert_eq(body.contains("discussions("), list is Discussions)
          assert_eq(body.contains("pullRequests("), list is PullRequests)
          calls.push(list)
          match list {
            Issues =>
              (
                200, b"{\"data\":{\"repository\":{\"nameWithOwner\":\"Org/Demo\",\"visibility\":\"PUBLIC\",\"hasIssuesEnabled\":true,\"issues\":{\"nodes\":[]}}}}",
              )
            Discussions =>
              (
                200, b"{\"data\":{\"repository\":{\"nameWithOwner\":\"org/demo\",\"visibility\":\"PRIVATE\",\"hasDiscussionsEnabled\":true,\"discussions\":{\"nodes\":[{\"id\":\"synthetic-node\"}]}}}}",
              )
            PullRequests => (403, b"")
          }
        }
      }
    })
    let site = { ..original, github: attempts, }
    let selections : Array[ReadOnlyArray[@app.GitHubList]] = [
      [Issues],
      [Discussions],
      [PullRequests],
      [Issues, Discussions],
      [Issues, PullRequests],
      [Discussions, PullRequests],
      @app.GitHubList::all(),
    ]
    let methods : Array[@app.GitHubReadMethod] = [Pat, Device, Saved]
    for credential in methods {
      for lists in selections {
        calls.clear()
        let plan = test_read_plan(lists, credential)
        let handle = site.prepare_test_reads(plan, clock)
        assert_true(
          site.account_test_call(test_storage_choice(false, true), handle~).status
          is BadInput,
        )
        assert_true(
          site.account_test_call(
            { "operation": "check_reads", "repository": "other/demo" },
            handle~,
          ).status
          is BadInput,
        )
        assert_true(calls.is_empty())
        let check = @app.GitHubIntent::CheckReads.body()
        let result = site.account_test_call(check, handle~)
        guard @app.GitHubAnswer::parse(assert_private_github_reply(result))
          is ReadResult(report) else {
          fail("Missing report")
        }
        assert_true(report.matches(plan))
        assert_eq(calls, lists.iter().to_array())
        if lists.contains(Issues) {
          assert_true(report.issues is PublicRead)
        }
        if lists.contains(Discussions) {
          assert_true(report.discussions is Readable)
        }
        if lists.contains(PullRequests) {
          assert_true(report.pulls is Unconfirmed)
        }
        assert_true(site.account_test_call(check, handle~).status is Forbidden)
      }
    }
    assert_eq(@fs.read_file(path).text(), before)
  })
}

///|
test "Repository evidence fails closed on partial, disabled, redirected and unavailable lists" {
  let repo = @app.WireRepositorySlug("org/demo")
  let classify = fn(status, text) {
    @core.github_list_outcome(repo, Issues, status, text)
  }
  for code in [403, 401, 404] {
    assert_true(classify(code, "") is Unconfirmed)
  }
  for code in [429, 500, 503, 302] {
    assert_true(classify(code, "") is Unavailable)
  }
  assert_eq(github_http_status(403, { "x-ratelimit-remaining": "0" }), 429)
  assert_eq(github_http_status(403, { "retry-after": "30" }), 429)
  assert_eq(github_http_status(403, {}), 403)
  let data = "\"data\":{\"repository\":{\"nameWithOwner\":\"org/demo\",\"visibility\":\"PUBLIC\",\"hasIssuesEnabled\":true,\"issues\":{\"nodes\":[]}}}"
  assert_true(
    classify(200, "{" + data + ",\"errors\":[{\"type\":\"FORBIDDEN\"}]}")
    is Unconfirmed,
  )
  assert_true(
    classify(200, "{" + data + ",\"errors\":[{\"type\":\"RATE_LIMITED\"}]}")
    is Unavailable,
  )
  for nodes in ["null", "[null]", "[{}]", "[{\"id\":\"a\"},{\"id\":\"b\"}]"] {
    assert_true(
      classify(200, "{" + data.replace(old="[]", new=nodes) + "}")
      is Unconfirmed,
    )
  }
  assert_true(
    classify(200, "{" + data.replace(old="org/demo", new="org/other") + "}")
    is Unconfirmed,
  )
  assert_true(
    classify(200, "{" + data.replace(old="true", new="false") + "}") is Disabled,
  )
  assert_true(classify(200, "{}") is Unconfirmed)
  assert_true(classify(200, "malformed") is Unavailable)
}

///|
async test "A cancelled review, replaced saved token or mismatched login cannot authorize a read" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let original = case.store_site(backend)
    ignore(original.store_confirm(original.store_review()))
    let users = Ref(0)
    let mismatch = Ref(false)
    let attempts = GitHubAttempts(send=wire => {
      guard wire is AuthenticatedUser(_) else {
        fail("Unexpected list request")
      }
      users.val += 1
      if mismatch.val {
        (200, b"{\"id\":12,\"login\":\"sam\"}")
      } else {
        (200, b"{\"id\":11,\"login\":\"sam\"}")
      }
    })
    let site = { ..original, github: attempts, }
    let plan = test_read_plan([Issues], Saved)
    let check = @app.GitHubIntent::CheckReads.body()
    let clock = Ref(0L)
    let cancel = site.prepare_test_reads(plan, clock)
    assert_true(
      site.account_test_call({ "operation": "cancel" }, handle=cancel).status
      is NoContent,
    )
    assert_true(
      site.account_test_call(check, handle=cancel).status is Forbidden,
    )
    let handle = site.prepare_test_reads(plan, clock)
    let key = backend.values.keys().to_array()[0]
    backend.values[key] = @device.Credential::parse("synthetic-replacement")
    assert_true(site.account_test_call(check, handle~).status is Refused)
    assert_eq(users.val, 2)
    let other = site.prepare_test_reads(plan, clock)
    mismatch.val = true
    assert_true(site.account_test_call(check, handle=other).status is Refused)
    let start = site.test_start()
    assert_true(
      site.account_test_call(
        @app.GitHubIntent::PrepareReads(plan).body(),
        handle=start,
      ).status
      is Refused,
    )
  })
}

///|
async test "Repository reads preserve the first success across a timeout and continue to the last list" {
  with_case(async fn(case) {
    let original = case.store_site(TestGitHubStore())
    ignore(original.store_confirm(original.store_review()))
    let clock = Ref(0L)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      match wire {
        AuthenticatedUser(_) => (200, b"{\"id\":11,\"login\":\"sam\"}")
        ReadList(_, _, Issues) =>
          (
            200, b"{\"data\":{\"repository\":{\"nameWithOwner\":\"org/demo\",\"visibility\":\"PRIVATE\",\"hasIssuesEnabled\":true,\"issues\":{\"nodes\":[]}}}}",
          )
        ReadList(_, _, Discussions) => {
          clock.val += 4000L
          (404, b"")
        }
        ReadList(_, _, PullRequests) => (404, b"")
        _ => fail("Unexpected device request")
      }
    })
    let site = { ..original, github: attempts, }
    let handle = site.prepare_test_reads(
      test_read_plan(@app.GitHubList::all(), Pat),
      clock,
    )
    let reply = site.account_test_call(
      @app.GitHubIntent::CheckReads.body(),
      handle~,
    )
    assert_true(
      @app.GitHubAnswer::parse(assert_private_github_reply(reply))
      is ReadResult(
        { issues: Readable, discussions: Unavailable, pulls: Unconfirmed, .. },
      ),
    )
  })
}

///|
async test "Device checks stop on disconnect before polling or during exchange" {
  with_case(async fn(case) {
    let original = case.store_site(TestGitHubStore())
    ignore(original.store_confirm(original.store_review()))
    for during in [true, false] {
      let clock = Ref(0L)
      let polls = Ref(0)
      let users = Ref(0)
      let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
        match wire {
          Challenge => (200, example_challenge)
          Exchange(_) => {
            polls.val += 1
            if during {
              ignore(original.store_disconnect())
            }
            (200, example_approval)
          }
          _ => {
            users.val += 1
            (401, b"")
          }
        }
      })
      let site = { ..original, github: attempts, }
      let handle = site.test_start()
      let plan = test_read_plan([PullRequests], Device)
      assert_true(
        site.account_test_call(
          @app.GitHubIntent::PrepareReads(plan).body(),
          handle~,
        ).status
        is Success,
      )
      if !during {
        ignore(original.store_disconnect())
      }
      clock.val = 5000L
      assert_true(
        site.account_test_call({ "operation": "poll" }, handle~).status
        is Refused,
      )
      assert_eq(polls.val, if during { 1 } else { 0 })
      assert_eq(users.val, 0)
      if during {
        ignore(original.store_confirm(original.store_review(existing=true)))
      }
    }
  })
}

///|
async test "A relink during the first or last repository probe retires all evidence" {
  with_case(async fn(case) {
    let original = case.store_site(TestGitHubStore())
    ignore(original.store_confirm(original.store_review()))
    for stop in [1, 3] {
      let calls = Ref(0)
      let attempts = GitHubAttempts(send=wire => {
        match wire {
          AuthenticatedUser(_) => (200, b"{\"id\":11,\"login\":\"sam\"}")
          ReadList(_, _, _) => {
            calls.val += 1
            if calls.val == stop {
              ignore(original.store_disconnect())
              ignore(
                original.store_confirm(original.store_review(existing=true)),
              )
            }
            (404, b"")
          }
          _ => fail("Unexpected request")
        }
      })
      let site = { ..original, github: attempts, }
      let handle = site.prepare_test_reads(
        test_read_plan(@app.GitHubList::all(), Pat),
        Ref(0L),
      )
      assert_true(
        site.account_test_call(@app.GitHubIntent::CheckReads.body(), handle~).status
        is Refused,
      )
      assert_eq(calls.val, stop)
    }
  })
}
