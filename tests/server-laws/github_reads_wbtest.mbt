///|
test "law: a repository review preserves exact numeric subject, selection and target across the private protocol" {
  @expect.for_all(
    (n : UInt64) => {
      let id = if n == 0UL { "1" } else { n.to_string() }
      let plan = @app.GitHubReadPlan(
        id,
        "org/r-" + id,
        [PullRequests, Issues],
        Device,
      )
      let json = ToJson::to_json(plan)
      let decoded = @app.GitHubReadPlan::parse(@json.parse(json.stringify()))
      let fields = @core.github_query(plan.repository, PullRequests).stringify()
      @expect.expect_all(s => {
        s.expect(decoded).to_equal(plan)
        s.expect(decoded.subject.to_string()).to_equal(id)
        s.expect(fields.contains("pullRequests(first:1)")).to_equal(true)
        s.expect(fields.contains("issues(")).to_equal(false)
        s.expect(fields.contains("discussions(")).to_equal(false)
      })
    },
    count=128,
    max_size=64,
    max_shrinks=100,
    seed=126UL,
  )
}

///|
test "Repository review rejects ambiguous or empty selections and foreign sources" {
  for
    text in [
      "org", "../r", "org/..", "org/r/x", "https://github.com/org/r", "org/r?x=1",
      "org/r#secret", "org/r ",
    ] {
    assert_true(
      (Some(@app.GitHubReadPlan("12", text, [Issues], Pat)) catch { _ => None })
      is None,
    )
  }
  assert_true(
    (Some(@app.GitHubReadPlan("12", "org/r", [], Pat)) catch { _ => None })
    is None,
  )
  assert_true(
    (Some(@app.GitHubReadPlan("12", "org/r", [Issues, Issues], Pat)) catch {
      _ => None
    })
    is None,
  )
  assert_true(
    @app.github_work_repository("https://github.com/org/r/discussions/9")
    is Some((_, Discussions)),
  )
  assert_true(
    @app.github_work_repository("https://github.com/org/r/pull/4")
    is Some((_, PullRequests)),
  )
  assert_true(
    @app.github_work_repository("https://github.com.example.org/org/r/issues/4")
    is None,
  )
  let choices = @app.github_catalog_repositories([
    "https://github.com/org/r/", "https://github.com/org/r", "https://github.com/other/r/issues/9",
    "https://example.org/o/r",
  ])
  assert_eq(choices.length(), 1)
  assert_eq(choices[0].to_string(), "org/r")
}
