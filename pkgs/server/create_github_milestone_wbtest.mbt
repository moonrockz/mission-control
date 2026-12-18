///|
async test "GitHub creation binds one review to source, account, destination and outgoing fields" {
  let original = milestone_text("Beta", "beta", fields="target: 2028-02-29\n")
  with_counterparts([("beta.md", original)], async fn(case) {
    let posts = []
    let file = "\{case.folder}/kb/beta.md"
    let mut reads_before_edit = 0
    let mut account = 1
    let mut repo_id = "repo-1"
    let mut lost = false
    let mut switch_during_lookup = false
    case.app.milestone_api = call => {
      match call {
        Viewer => {
          if reads_before_edit > 0 {
            reads_before_edit -= 1
            if reads_before_edit == 0 {
              put_text(file, original + "\nEdited during lookup.\n")
            }
          }
          "{\"id\":\{account},\"login\":\"alex\"}"
        }
        Repository(_) => {
          if switch_during_lookup {
            account += 1
          }
          "{\"node_id\":\"\{repo_id}\",\"full_name\":\"Acme/Billing\"}"
        }
        Publish(_, _) => {
          posts.push(call.body())
          assert_eq(call.args(), [
            "api", "--hostname", "github.com", "--method", "POST", "--input", "-",
            "https://api.github.com/repos/acme/billing/milestones",
          ])
          if lost {
            fail("diagnostic must not escape")
          }
          "{\"url\":\"https://api.github.com/repos/Acme/Billing/milestones/7\",\"number\":7,\"title\":\"Beta\",\"state\":\"open\"}"
        }
      }
    }
    let req : @app.CreateGitHubMilestone = {
      workspace: case.workspace,
      milestone: "kb:/beta.md",
      repository: Some("acme/billing"),
      title: None,
      description: None,
      due: None,
      confirm: None,
    }
    let create = async fn(r : @app.CreateGitHubMilestone) {
      case.app.create_github_milestone(r)
    }
    let review = async fn() {
      let answer = create(req)
      guard answer is Review(info) else { fail(@debug.to_string(answer)) }
      assert_eq(info.fields, {
        title: "Beta",
        description: "Text.",
        due: "2028-02-29",
      })
      assert_eq(info.login, "alex")
      { ..req, confirm: Some(info.confirmation), }
    }
    assert_true(create({ ..req, repository: None, }) is Draft(_))
    assert_true(create({ ..req, due: Some("2027-02-29"), }) is Refused(_))
    assert_true(create({ ..req, repository: Some("../other"), }) is Refused(_))
    let changed = review()
    assert_true(create({ ..changed, title: Some("Changed"), }) is Refused(_))
    let moved = review()
    repo_id = "repo-2"
    assert_true(create(moved) is Refused(_))
    let switched = review()
    account = 2
    assert_true(create(switched) is Refused(_))
    let mid_lookup = review()
    switch_during_lookup = true
    assert_true(create(mid_lookup) is Refused(_))
    switch_during_lookup = false
    let revoked = review()
    let signed_out = { ..case.app, milestone_active: (_, _) => false, }
    assert_true(signed_out.create_github_milestone(revoked) is Refused(_))
    let expired = review()
    case.now.val += 300001L
    assert_true(create(expired) is Refused(_))
    assert_true(posts.is_empty())
    let ready = review()
    assert_eq(
      create(ready),
      Created("https://github.com/acme/billing/milestone/7"),
    )
    assert_true(create(ready) is Refused(_))
    assert_eq(posts.length(), 1)
    assert_eq(@json.parse(posts[0]), {
      "title": "Beta",
      "description": "Text.",
      "state": "open",
      "due_on": "2028-02-29T00:00:00Z",
    })
    assert_eq(text_of_file(file), original)
    lost = true
    let retry = review()
    assert_true(create(retry) is Uncertain(_))
    assert_true(create(retry) is Refused(_))
    let stale = review()
    put_text(file, original + "\nEdited.\n")
    assert_true(create(stale) is Refused(_))
    let last_read = review()
    reads_before_edit = 2
    assert_true(create(last_read) is Refused(_))
    assert_eq(text_of_file(file), original + "\nEdited during lookup.\n")
    assert_eq(posts.length(), 2)
  })
}

///|
async test "removing a project during GitHub confirmation leaves its milestone unpublished" {
  let original = milestone_text("Beta", "beta")
  with_counterparts([("beta.md", original)], async fn(case) {
    let site = case.app.test_github_site(GitHubAttempts())
    let mut remove = false
    let mut posts = 0
    case.app.milestone_api = call => {
      match call {
        Viewer => "{\"id\":1,\"login\":\"alex\"}"
        Repository(_) => {
          if remove {
            ignore(site.app.remove_project(case.workspace.project))
          }
          "{\"node_id\":\"repo-1\",\"full_name\":\"acme/billing\"}"
        }
        Publish(_, _) => {
          posts += 1
          fail("Unexpected publication.")
        }
      }
    }
    let create = async fn(confirm : String?) -> @app.GitHubMilestoneReply {
      let request : @app.CreateGitHubMilestone = {
        workspace: case.workspace,
        milestone: "kb:/beta.md",
        repository: Some("acme/billing"),
        title: None,
        description: None,
        due: None,
        confirm,
      }
      @json.from_json(
        site.call(
          Program,
          @app.create_github_milestone.name(),
          request.to_json(),
        ),
      )
    }
    let preview = create(None)
    guard preview is Review(info) else { fail(@debug.to_string(preview)) }
    remove = true
    let result = create(Some(info.confirmation))
    assert_true(
      site.app.ensure_project_registered(case.workspace.project) is Err(_),
    )
    assert_eq(text_of_file("\{case.folder}/kb/beta.md"), original)
    assert_eq(posts, 0)
    assert_true(result is Refused(_))
  })
}

///|
test "publication accepts only full calendar dates and bounded text" {
  let fields : @app.GitHubMilestoneFields = {
    title: "x".repeat(256),
    description: "a".repeat(8192),
    due: "2028-02-29",
  }
  assert_true(PublicationFields::parse(fields) is Ok(_))
  for title in ["", "x".repeat(257), "hello\nworld", "\u007f"] {
    assert_true(
      PublicationFields::parse({ ..fields, title, }) is Err(InvalidTitle),
    )
  }
  for description in ["a".repeat(8193), "\u0000"] {
    assert_true(
      PublicationFields::parse({ ..fields, description, })
      is Err(InvalidDescription),
    )
  }
  for due in ["2027-02", "2027-02-29"] {
    assert_true(
      PublicationFields::parse({ ..fields, due, }) is Err(InvalidDate),
    )
  }
}

///|
test "GitHub creation sends literal fields only on stdin and rejects invalid receipts" {
  let repo = @app.WireRepositorySlug("acme/billing")
  let fields : @app.GitHubMilestoneFields = {
    title: "@private",
    description: "",
    due: "",
  }
  guard PublicationFields::parse(fields) is Ok(publication) else {
    fail("Invalid fields.")
  }
  let call = MilestoneCall::Publish(repo, publication)
  assert_false(call.args().contains("@private"))
  assert_eq(@json.parse(call.body()), { "title": "@private", "state": "open" })
  assert_true(tool_refusal(tool_call("gh", call.args())) is Some(_))
  assert_eq(
    MilestoneCall::Viewer.args().last(),
    Some("https://api.github.com/user"),
  )
  assert_eq(
    MilestoneCall::Repository(repo).args().last(),
    Some("https://api.github.com/repos/acme/billing"),
  )
  let receipt = "{\"number\":7,\"title\":\"@private\",\"state\":\"open\",\"url\":\"https://api.github.com/repos/other/repo/milestones/7\"}"
  assert_true(
    (Some(created_milestone(receipt, repo, fields)) catch { _ => None }) is None,
  )
}
