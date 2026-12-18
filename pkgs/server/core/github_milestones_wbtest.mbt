///|
let milestone_address = "https://github.com/acme/billing/milestone/7"

///|
/// One page as GitHub gives it. A list of IDs or numbers that ends with a cursor
/// has a next page.
fn milestone_reply(
  items~ : Array[String],
  pulls~ : Array[(Int32, Bool)],
  detailed~ : Bool = false,
  item_total~ : Int32 = items.length(),
  pull_total~ : Int32 = pulls.length(),
  item_next? : String,
  pull_next? : String,
  repository~ : String = "acme/billing",
  title~ : String = "Corrections",
  state~ : String = "OPEN",
) -> String {
  fn page(total : Int32, next : String?, nodes : Array[Json]) -> Json {
    {
      "totalCount": ToJson::to_json(total),
      "pageInfo": {
        "hasNextPage": Json::boolean(next is Some(_)),
        "endCursor": match next {
          Some(cursor) => Json::string(cursor)
          None => if nodes.is_empty() { Json::null() } else { "ZW5k" }
        },
      },
      "nodes": Json::array(nodes),
    }
  }
  let reply : Json = {
    "data": {
      "repository": {
        "nameWithOwner": Json::string(repository),
        "milestone": {
          "number": 7,
          "title": Json::string(title),
          "state": Json::string(state),
          "closedItems": { "totalCount": 1 },
          "items": page(
            item_total,
            item_next,
            items.mapi((i, id) => {
              if detailed {
                (
                  {
                    "id": Json::string(id),
                    "number": ToJson::to_json(i + 1),
                    "title": Json::string("I".repeat(180)),
                    "state": if i == 0 {
                      "CLOSED"
                    } else {
                      "OPEN"
                    },
                  } : Json)
              } else {
                ({ "id": Json::string(id) } : Json)
              }
            }),
          ),
          "mergedPulls": { "totalCount": 1 },
          "pulls": page(
            pull_total,
            pull_next,
            pulls.map(pull => {
              if detailed {
                return (
                  {
                    "number": ToJson::to_json(pull.0),
                    "merged": Json::boolean(pull.1),
                    "title": Json::string("P".repeat(180)),
                    "state": "CLOSED",
                  } : Json)
              }
              (
                {
                  "number": ToJson::to_json(pull.0),
                  "merged": Json::boolean(pull.1),
                } : Json)
            }),
          ),
        },
      },
    },
  }
  reply.stringify()
}

///|
/// Runs an inquiry with one answer for each call, in order.
fn[T] with_answers(
  inquiry : Inquiry[T],
  answers : Array[ToolAnswer],
  calls~ : Array[ReadOnlyArray[String]] = [],
) -> T raise {
  for step = inquiry, next = 0 {
    match step {
      Done(value) => {
        assert_eq(next, answers.length())
        break value
      }
      Run(call, resume_fn) => {
        calls.push(call.args)
        if call.program == ToolName::gh() {
          assert_true(is_counterpart_read(call.args))
        }
        guard next < answers.length() else { fail("one call too many") }
        continue resume_fn(answers[next]), next + 1
      }
      _ => fail("the reader only runs tools")
    }
  }
}

///|
fn exited(stdout : String, code~ : Int32 = 0) -> ToolAnswer {
  Exited(code~, stdout~, stderr="")
}

///|
fn read_with(
  answers : Array[ToolAnswer],
  calls~ : Array[ReadOnlyArray[String]] = [],
) -> Result[CounterpartSnapshot, CounterpartFailure] raise {
  let source = GitHubMilestones()
  let address = CounterpartSource::address(
    source,
    @planning.MappedAddress::parse(milestone_address).unwrap(),
  ).unwrap()
  with_answers(
    CounterpartSource::read(source, FolderPath("/work", Linux), address),
    answers,
    calls~,
  )
}

///|
fn failure_of(answers : Array[ToolAnswer]) -> String raise {
  match read_with(answers) {
    Err(failure) => failure.reason
    Ok(_) => fail("the read worked")
  }
}

///|
test "each form of an address is one GitHub milestone" {
  let source = CounterpartSources::standard()
  for
    text in [
      milestone_address, "https://github.com/Acme/Billing/milestone/7", "HTTPS://GitHub.com/acme/billing/milestone/7/",
      "https://www.github.com/acme/billing/milestone/7?closed=1", "https://github.com/acme/billing/milestone/7/?closed=1#x",
    ] {
    let address = @planning.MappedAddress::parse(text).unwrap()
    assert_eq(source.key(address), milestone_address)
    guard source.of(address) is Some((platform, _)) else {
      fail("no platform for \{text}")
    }
    assert_eq(platform.label(), "GitHub milestone")
  }
  for
    text in [
      "https://github.com/acme/billing/milestone/0", "https://github.com/acme/billing/milestone/07",
      "https://github.com/acme/billing/milestone/x", "https://github.com/acme/billing/milestone/1234567890",
      "https://github.com/acme/billing/milestones", "https://github.com/acme/../milestone/7",
      "https://github.com/acme/billing/issues/7", "https://github.com.evil.example/acme/billing/milestone/7",
      "https://github.com/acme/billing/milestone/7/extra", "https://tracker.example/versions/7",
    ] {
    let address = @planning.MappedAddress::parse(text).unwrap()
    assert_true(source.of(address) is None)
    assert_eq(source.key(address), text)
  }
}

///|
test "one page gives the facts and the items" {
  let calls = []
  guard read_with(
      [
        exited(
          milestone_reply(items=["I_1", "I_2"], pulls=[(11, true), (12, false)]),
        ),
      ],
      calls~,
    )
    is Ok(snapshot) else {
    fail("no facts")
  }
  assert_eq(calls.length(), 1)
  assert_eq(snapshot.title, "Corrections")
  assert_eq(snapshot.address.to_string(), milestone_address)
  assert_eq(snapshot.state, Open)
  assert_eq(snapshot.totals, {
    work_items: 2,
    closed_work_items: 1,
    pull_requests: 2,
    merged_pull_requests: 1,
  })
  guard snapshot.items is All(items) else { fail("no items") }
  assert_eq(items.length(), 4)
  assert_eq(items[0], WorkItem(OutsideWorkItem::parse("I_1").unwrap()))
  guard items[2] is PullRequest(forge~, repository~, number~, merged=true) else {
    fail("no pull request")
  }
  assert_eq(forge.to_string(), "github.com")
  assert_eq(repository.to_string(), "acme/billing")
  assert_eq(number.to_int(), 11)
}

///|
test "a full page of titles keeps issue states and distinguishes closed pulls from merges" {
  let text = milestone_reply(
    items=Array::makei(100, i => "I_\{i}"),
    pulls=Array::makei(100, i => (i + 101, i == 0)),
    detailed=true,
  )
  assert_true(text.length() > 32768)
  guard read_with([exited(text)]) is Ok({ items: All(rows), .. }) else {
    fail("expected detailed page")
  }
  assert_eq(rows.length(), 200)
  guard rows[0] is Described(_, issue) &&
    rows[100] is Described(_, merged) &&
    rows[101] is Described(_, closed) else {
    fail("missing display facts")
  }
  assert_eq(issue.title, "I".repeat(180))
  assert_eq(issue.status, Closed)
  assert_eq(issue.url, Some("https://github.com/acme/billing/issues/1"))
  assert_eq(merged.status, Merged)
  assert_eq(closed.status, Closed)
  assert_eq(closed.reference, "acme/billing#102")
  let rejected_title = text.replace(old="I".repeat(180), new="A\\u2028B")
  guard read_with([exited(rejected_title)]) is Ok({ items: All(other), .. }) &&
    other[0] is Described(_, fallback) else {
    fail("lost the issue")
  }
  assert_eq(fallback.title, "acme/billing#1")
  assert_eq(fallback.url, issue.url)
  assert_eq(fallback.status, issue.status)
}

///|
test "three pages give each item one time" {
  let calls = []
  let result = read_with(
    [
      exited(
        milestone_reply(items=["I_1", "I_2"], item_total=4, item_next="aTE=", pulls=[
          (11, true),
        ]),
      ),
      // The first list moved during the read, so one issue is here two times.
      exited(
        milestone_reply(
          items=["I_2", "I_3"],
          item_total=4,
          item_next="aTI=",
          pulls=[],
          pull_total=1,
        ),
      ),
      exited(
        milestone_reply(items=["I_4"], item_total=4, pulls=[], pull_total=1),
      ),
    ],
    calls~,
  )
  guard result is Ok({ items: All(items), totals, .. }) else {
    fail("no items")
  }
  assert_eq(items.length(), 5)
  assert_eq(totals.work_items, 4)
  assert_true(!calls[0].iter().any(arg => arg.has_prefix("items=")))
  assert_true(calls[1].contains("items=aTE="))
  assert_true(calls[1].contains("pulls=ZW5k"))
  assert_true(calls[2].contains("items=aTI="))
  assert_true(calls[2].contains("pulls=ZW5k"))
}

///|
test "a counterpart with too many items has its totals and no item" {
  for totals in ([(1001, 0), (0, 1001)] : Array[(Int32, Int32)]) {
    let (item_total, pull_total) = totals
    guard read_with([
        exited(
          milestone_reply(
            items=["I_1"],
            item_total~,
            item_next="aTE=",
            pulls=[],
            pull_total~,
          ),
        ),
      ])
      is Ok(snapshot) else {
      fail("no facts")
    }
    assert_eq(snapshot.items, TooMany)
    assert_eq(snapshot.totals.work_items, item_total)
    assert_eq(snapshot.totals.pull_requests, pull_total)
  }
}

///|
test "a read ends after ten pages" {
  let page = exited(
    milestone_reply(items=["I_1"], item_total=1000, item_next="aTE=", pulls=[]),
  )
  assert_eq(failure_of(Array::make(10, page)), gh_no_answer)
}

///|
test "a repository with a new name gives its current address" {
  guard read_with([
      exited(
        milestone_reply(
          items=[],
          pulls=[(11, false)],
          repository="Acme/Payments",
          state="CLOSED",
        ),
      ),
    ])
    is Ok(snapshot) else {
    fail("no facts")
  }
  assert_eq(
    snapshot.address.to_string(),
    "https://github.com/acme/payments/milestone/7",
  )
  assert_eq(snapshot.state, Closed)
  guard snapshot.items is All([PullRequest(repository~, ..)]) else {
    fail("no pull request")
  }
  assert_eq(repository.to_string(), "Acme/Payments")
}

///|
test "each failure tells the person what to do" {
  let missing =
    #|{"data":{"repository":null},"errors":[{"type":"NOT_FOUND","path":["repository"],"message":"Could not resolve to a Repository."}]}
  let no_milestone =
    #|{"data":{"repository":{"nameWithOwner":"acme/billing","milestone":null}}}
  let other =
    #|{"data":null,"errors":[{"type":"RATE_LIMITED","message":"Later."}]}
  for
    pair in [
      (ToolAnswer::NotInstalled, gh_not_installed),
      (exited("", code=4), gh_without_login),
      (exited(missing, code=1), gh_no_milestone),
      (exited(no_milestone), gh_no_milestone),
      (exited(other, code=1), gh_no_answer),
      (exited("not JSON", code=1), gh_no_answer),
      (exited(missing, code=2), gh_no_answer),
      (TimedOut, gh_no_answer),
      (Failed("a private path"), gh_no_answer),
    ] {
    assert_eq(failure_of([pair.0]), pair.1)
  }
}

///|
test "an answer that is not complete gives no facts" {
  let good = milestone_reply(items=["I_1"], pulls=[(11, true)])
  assert_true(read_with([exited(good)]) is Ok(_))
  for
    change in [
      ("\"totalCount\":1,", ""),
      ("\"closedItems\"", "\"other\""),
      ("\"mergedPulls\"", "\"other\""),
      ("\"pulls\"", "\"other\""),
      ("\"I_1\"", "null"),
      ("\"I_1\"", "\"@file\""),
      ("{\"id\":\"I_1\"}", "null"),
      ("\"merged\":true", "\"merged\":null"),
      ("\"number\":11", "\"number\":0"),
      ("\"number\":11", "\"number\":1.5"),
      ("\"number\":7", "\"number\":8"),
      ("Corrections", "Correct\\u001bions"),
      ("\"Corrections\"", "\" \""),
      ("\"OPEN\"", "\"LOCKED\""),
      ("\"hasNextPage\":false", "\"hasNextPage\":null"),
      ("acme/billing", "acme"),
      ("\"data\":", "\"errors\":[{}],\"data\":"),
    ] {
    let bad = good.replace(old=change.0, new=change.1)
    assert_not_eq(bad, good)
    assert_eq(failure_of([exited(bad)]), gh_wrong_answer)
  }
  assert_eq(
    failure_of([exited("x".repeat(counterpart_page_bytes + 1))]),
    gh_wrong_answer,
  )
}

///|
test "a page that goes on needs its end and its items" {
  let good = milestone_reply(items=["I_1"], item_next="aTE=", pulls=[])
  for
    change in [
      ("\"aTE=\"", "null"),
      ("\"aTE=\"", "\"@file\""),
      ("\"aTE=\"", "\"\""),
      ("{\"id\":\"I_1\"}", ""),
    ] {
    let bad = good.replace(old=change.0, new=change.1)
    assert_not_eq(bad, good)
    assert_eq(failure_of([exited(bad)]), gh_wrong_answer)
  }
}

///|
/// The result of the list, with the answers for `git` and `gh`.
fn choices_with(
  answers : Array[ToolAnswer],
  from? : String,
  calls~ : Array[ReadOnlyArray[String]] = [],
) -> Result[CounterpartList, CounterpartFailure] raise {
  with_answers(
    CounterpartSource::choices(
      GitHubMilestones(),
      FolderPath("/work", Linux),
      from,
    ),
    answers,
    calls~,
  )
}

///|
let choices_reply =
  #|{"data":{"repository":{"nameWithOwner":"Acme/Billing","milestones":{"pageInfo":{"hasNextPage":true},"nodes":[{"number":7,"title":"Corrections","dueOn":"2027-03-31T00:00:00Z"},{"number":8,"title":"Later","dueOn":null}]}}}}

///|
test "the list has the open milestones of the remote origin" {
  for
    remote in [
      "https://github.com/acme/billing.git\n", "https://github.com/acme/billing/\n",
      "git@github.com:acme/billing.git\n", "ssh://git@github.com/acme/billing\n",
    ] {
    let calls = []
    let result = choices_with([exited(remote), exited(choices_reply)], calls~)
    guard result is Ok(list) else { fail("no list for \{remote}") }
    assert_eq(calls[0], ["config", "--get", "remote.origin.url"])
    assert_true(calls[1].contains("owner=acme"))
    assert_eq(list, {
      place: "Acme/Billing",
      choices: [
        {
          address: milestone_address,
          title: "Corrections",
          due: Some("2027-03-31"),
        },
        {
          address: "https://github.com/acme/billing/milestone/8",
          title: "Later",
          due: None,
        },
      ],
      more: true,
    })
  }
}

///|
test "a list names the place that it cannot use" {
  for
    answer in [
      exited("https://gitlab.com/acme/billing.git\n"),
      exited("", code=1),
      NotInstalled,
    ] {
    guard choices_with([answer]) is Err({ reason, }) else { fail("a list") }
    assert_true(reason.contains("no remote `origin` on GitHub"))
  }
  guard choices_with([], from="acme") is Err({ reason, }) else {
    fail("a list")
  }
  assert_true(reason.contains("`acme` is not a GitHub repository"))
  guard choices_with([NotInstalled], from="acme/billing") is Err({ reason, }) else {
    fail("a list")
  }
  assert_eq(reason, gh_not_installed)
  let missing =
    #|{"data":{"repository":null},"errors":[{"type":"NOT_FOUND","path":["repository"],"message":"No."}]}
  guard choices_with([exited(missing, code=1)], from="acme/billing")
    is Err({ reason, }) else {
    fail("a list")
  }
  assert_true(reason.contains("no repository `acme/billing`"))
}

///|
test "only the two fixed queries with valid variables are reads" {
  let place = GitHubPlace::parse("acme/billing").unwrap()
  let locator = MilestoneLocator::{ place, number: 7, }
  let cursor = PageCursor::parse("aTE=")
  let calls = [
    milestone_arguments(locator, None, None),
    milestone_arguments(locator, cursor, None),
    milestone_arguments(locator, None, cursor),
    milestone_arguments(locator, cursor, cursor),
    graphql_arguments(open_milestones_query, place),
  ]
  for args in calls {
    assert_true(is_counterpart_read(ReadOnlyArray::from_array(args)))
    for i in 0..<args.length() {
      for value in ["x", "@file", "query=mutation { x }", "-F", "owner=@file"] {
        if args[i] == value {
          continue
        }
        let changed = args.copy()
        changed[i] = value
        assert_false(is_counterpart_read(ReadOnlyArray::from_array(changed)))
      }
    }
    for extra in [["--paginate"], ["-F", "x=@file"], ["-f", "owner=other"]] {
      assert_false(
        is_counterpart_read(ReadOnlyArray::from_array([..args, ..extra])),
      )
    }
  }
  for
    change in [
      ("owner=acme", "owner=../x"),
      ("owner=acme", "owner="),
      ("name=billing", "name=@file"),
      ("number=7", "number=0"),
      ("number=7", "number=7 "),
      ("number=7", "number=-1"),
      ("items=aTE=", "items=@file"),
      ("items=aTE=", "items="),
      ("pulls=aTE=", "pulls=a b"),
    ] {
    let changed = calls[3].map(arg => {
      if arg == change.0 {
        change.1
      } else {
        arg
      }
    })
    assert_not_eq(changed, calls[3])
    assert_false(is_counterpart_read(ReadOnlyArray::from_array(changed)))
  }
  assert_false(is_counterpart_read([]))
}

///|
test "an issue has the same work item as when a person tracks it" {
  let workspace = @app.WorkspaceRef::{
    project: @app.ProjectId("urn:mc:proj:docs-aabbccdd"),
    workspace: @app.WorkspaceId("urn:mc:ws:payments-11223344"),
  }
  let item = OutsideWorkItem::parse("I_42").unwrap()
  assert_eq(
    CounterpartSource::work_item(GitHubMilestones(), workspace, item),
    Some(IssueKey(workspace, "I_42").work_item()),
  )
}
