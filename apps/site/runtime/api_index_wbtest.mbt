///|
test "API index markers follow root, project and next bases" {
  let html = "<a href=\"mission-control-route://api-index\">API</a><a href=\"https://example.test/\">External</a>"
  for base in ["/", "/mission-control/", "/mission-control/next/"] {
    let result = resolve_api_index("index.html", html, @policy.BasePath(base))
    assert_true(result.contains("href=\"\{base}api/\""))
    assert_true(result.contains("href=\"https://example.test/\""))
    assert_false(result.contains("mission-control-route://"))
  }
}

///|
test "unknown compatibility routes fail with their source" {
  let problems = try {
    ignore(
      resolve_api_index(
        "docs/guide/index.html",
        "<a href=\"mission-control-route://typo\">Bad</a>",
        @policy.BasePath("/"),
      ),
    )
    []
  } catch {
    @model.Invalid(problems) => problems
    error => fail("unexpected: \{error}")
  }
  assert_eq(problems.length(), 1)
  assert_eq(problems[0].file, "docs/guide/index.html")
}

///|
async test "compatibility links require an actual generated API index" {
  let out = @fs.tmpdir(prefix="mc-api-index")
  defer @fs.rmdir(out, recursive=true)
  write(
    out, "index.html", "<!doctype html><html><head><title>Home</title></head><body><a href=\"mission-control-route://api-index\">API</a></body></html>",
  )
  let problems = try {
    finish_site_links(out, @policy.BasePath("/example/"))
    []
  } catch {
    @model.Invalid(problems) => problems
    error => fail("unexpected: \{error}")
  }
  assert_eq(problems.length(), 1)
  write(
    out, "api/index.html", "<!doctype html><html><head><title>API</title></head><body>API</body></html>",
  )
  finish_site_links(out, @policy.BasePath("/example/"))
  assert_eq(@host.check(out, "/example/"), [])
  let html = @fs.read_file(out + "/index.html").text()
  assert_true(html.contains("href=\"/example/api/\""))
  assert_false(html.contains("mission-control-route://"))
}
