///|
async test "a preview write rechecks the style sheet before either log and replays its source context after restart" {
  with_comments(async fn(c) {
    let source = "[Reader](demo/index.html)\n"
    let page = "openspec/changes/add-thing/demo/index.html"
    let sheet = "openspec/changes/add-thing/demo/theme.css"
    let html = "<h1>Title</h1><link rel='stylesheet' href='theme.css'>"
    c.write(proposal_path, source)
    c.write(page, html)
    c.write(sheet, "body{color:blue}")
    let request : @app.ReadReviewFiles = {
      workspace: c.workspace,
      document: proposal_path,
      revision: @text.fingerprint(@text.document_text(source)).as_str(),
      snapshot: None,
    }
    let manifest = c.call(@app.read_review_files, request) catch {
      Refusal(reason) => fail(reason)
      error => raise error
    }
    let target : @app.PreviewTarget = {
      document: proposal_path,
      revision: request.revision,
      page,
      snapshot: manifest.snapshot,
      selection: Some({ start: 4, end: 9, exact: "Title", }),
    }
    let before = c.snapshot()
    c.write(sheet, "body{color:red}")
    let write : @app.AddComment = {
      workspace: c.workspace,
      target: Preview(target),
      text: "Question about the title",
    }
    assert_true(c.refusal(@app.add_comment, write).contains("changed"))
    assert_eq(c.snapshot(), before)
    c.write(sheet, "body{color:blue}")
    let added = c.add(Preview(target), write.text) catch {
      Refusal(reason) => fail(reason)
      error => raise error
    }
    let thread = added.documents[0].threads[0]
    guard thread.preview is Some(context) && thread.range is Some(anchor) else {
      fail("the thread lost its preview context")
    }
    assert_eq(context.document, proposal_path)
    assert_eq(context.page, page)
    assert_eq(context.snapshot, manifest.snapshot)
    assert_eq(context.revision, manifest.revision)
    assert_eq(context.dependencies.length(), 1)
    assert_eq(context.dependencies[0].path, sheet)
    assert_eq(context.dependencies[0].digest, manifest.files[1].fingerprint)
    assert_eq(context.digest, manifest.files[0].fingerprint)
    assert_true(context.item.has_prefix("urn:mc:intent:"))
    assert_eq(anchor.exact, "Title")
    let logs = c.snapshot()
    c.write(sheet, "body{color:green}")
    assert_true(c.refusal(@app.add_comment, write).contains("changed"))
    assert_eq(c.snapshot(), logs)
    @async.with_task_group(async fn(group) {
      let app = comments_app(
        c.app.folder,
        group,
        c.clock,
        projects=c.app.projects,
      )
      let restarted = { ..c, app, }
      let after = restarted.list()
      assert_eq(after.documents[0].threads[0], thread)
      let current = restarted.call(@app.read_review_files, request) catch {
        Refusal(reason) => fail(reason)
        error => raise error
      }
      assert_true(current.snapshot != context.snapshot)
    })
  })
}

///|
async test "the page keeps nested dependencies regardless of which link the caller put first" {
  with_comments(async fn(c) {
    let page = "openspec/changes/add-thing/demo.html"
    let sheet = "openspec/changes/add-thing/theme.css"
    let image = "openspec/changes/add-thing/bg.png"
    c.write(
      page, "<script>const markup = \"<img src='dynamic.png'>\"</script><!-- <img src='old.png'> --><link href='theme.css' rel='stylesheet'><script src='demo.js'></script>",
    )
    c.write("openspec/changes/add-thing/demo.js", "const name = 1")
    c.write(sheet, "body{background:url(bg.png)}")
    c.write(image, "background")
    for
      source in [
        "[CSS](theme.css) [Example](demo.html)", "[Example](demo.html) [CSS](theme.css)",
      ] {
      c.write(proposal_path, source)
      let request : @app.ReadReviewFiles = {
        workspace: c.workspace,
        document: proposal_path,
        revision: @text.fingerprint(@text.document_text(source)).as_str(),
        snapshot: None,
      }
      let files = c.call(@app.read_review_files, request)
      for link in files.links {
        if link.problem is Some(problem) {
          fail(link.destination + ": " + problem)
        }
      }
      let target : @app.PreviewTarget = {
        document: proposal_path,
        revision: request.revision,
        page,
        snapshot: files.snapshot,
        selection: None,
      }
      ignore(
        c.add(Preview(target), "Review the background") catch {
          Refusal(reason) => fail(reason)
          error => raise error
        },
      )
      let replay = c.list()
      for thread in replay.documents[0].threads {
        guard thread.preview is Some(context) else { fail("missing context") }
        assert_eq(context.dependencies.length(), 3)
        assert_true(context.dependencies.iter().any(file => file.path == image))
      }
    }
  })
}
