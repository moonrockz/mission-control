///|
async test "HTML design selection follows the change schema and preserves the score of the selected packet" {
  with_workspace_app(
    "html-design",
    async fn(root) {
      let os = below(root, "openspec")
      let changes = below(os, "changes")
      let change = below(changes, "sample")
      mkdir_p(os)
      mkdir_p(changes)
      mkdir_p(change)
      @fs.write_file(below(change, "proposal.md"), "# A proposal\n")
      @fs.write_file(below(change, "design.html"), "<h1>Sample design</h1>\n")
    },
    async fn(app, ws, root) {
      let change = below(below(below(root, "openspec"), "changes"), "sample")
      let packet = async fn() -> @app.WorkspaceIntent {
        @json.from_json(
          app.call(@app.list_workspace_intent.name(), ws.to_json()),
        )
      }
      let evaluate = async fn() -> @app.WorkspaceSdlc {
        @json.from_json(
          app.call(@app.evaluate_workspace_sdlc.name(), ws.to_json()),
        )
      }
      let html = "openspec/changes/sample/design.html"
      let md = "openspec/changes/sample/design.md"
      let is_member = async fn(path : String) -> Bool {
        let request : @app.ReadResourceView = { workspace: ws, path, }
        let view : @app.ResourceViewReply = @json.from_json(
          app.call(@app.read_resource_view.name(), request.to_json()),
        )
        view.facts
        .iter()
        .any(f => f.key == "member-of" && f.origins.contains(BuiltIn))
      }
      let check_design = fn(
        reply : @app.WorkspaceIntent,
        expected : String,
      ) -> Unit raise {
        let docs = reply.items[0].packet.documents
        assert_eq(docs.length(), 2)
        assert_eq(docs[1].role, Design)
        assert_eq(docs[1].path, expected)
        guard docs[1].review is Some(review) else {
          fail("missing review metadata")
        }
        assert_eq(
          review.media_type,
          if expected == html {
            "text/html"
          } else {
            "text/markdown"
          },
        )
        assert_eq(
          review.revision,
          @text.fingerprint(
            @text.document_text(docs[1].source_lines.iter().join("\n")),
          ).as_str(),
        )
      }
      let related = async fn(
        reply : @app.WorkspaceIntent,
        other : String,
      ) -> Unit {
        let doc = reply.items[0].packet.documents[1]
        guard doc.review is Some(review) else { fail("no design metadata") }
        assert_eq(review.related_design, Some(other))
        let request : @app.ReadReviewFiles = {
          workspace: ws,
          document: doc.path,
          revision: review.revision,
          snapshot: None,
        }
        let result : @app.ReviewFiles = @json.from_json(
          app.call(@app.read_review_files.name(), @json.to_json(request)),
        )
        assert_eq(result.files.length(), 1)
        assert_eq(result.files[0].path, other)
      }
      check_design(packet(), html)
      let first = evaluate().evaluations[0]
      guard first.contract is Evaluated(produces~, ..) else {
        fail("the proposal stage must have a contract")
      }
      assert_true(
        produces
        .iter()
        .any(e => {
          e.status is Present &&
          e.artifacts.iter().any(a => a.path == Some(html))
        }),
      )
      assert_true(is_member(html))
      @fs.write_file(below(change, "design.md"), "# Alternative\n")
      check_design(packet(), md)
      related(packet(), html)
      let metadata = below(change, ".openspec.yaml")
      @fs.write_file(metadata, "schema: html-design\n")
      check_design(packet(), html)
      related(packet(), md)
      assert_false(is_member(md))
      assert_true(is_member(html))
      let second = evaluate().evaluations[0]
      assert_eq(second.member_count, first.member_count)
      assert_eq(second.outcome, first.outcome)
      @fs.write_file(below(change, "design.md"), "# Different alternative\n")
      let after = evaluate().evaluations[0]
      assert_eq(after.member_count, first.member_count)
      assert_eq(after.outcome, first.outcome)
      @fs.write_file(metadata, "schema: moonrockz-design\n")
      check_design(packet(), md)
      let selected = evaluate().evaluations[0]
      assert_eq(selected.member_count, 2)
      assert_true(is_member(md))
      assert_false(is_member(html))
      @fs.write_file(below(change, "design.html"), "<h1>Updated example</h1>")
      let markdown = evaluate().evaluations[0]
      assert_eq(markdown.member_count, selected.member_count)
      assert_eq(markdown.outcome, selected.outcome)
    },
  )
}

///|
async test "review files keep linked images and nested styles in one live change snapshot" {
  let document = "openspec/changes/example/proposal.md"
  let source =
    #|[Open](demo/index.html) [Again](demo/index.html)
    #|![Sample](demo/img.png)
    #|[Missing](deleted.png)
    #|[Other change](../other/design.html)
    #|[Outside](%2e%2e/other/design.html)
    #|Inline code `[unrelated](unused.html)`
  let sheet = "openspec/changes/example/demo/styles/page.css"
  let theme = "openspec/changes/example/demo/styles/theme.css"
  let palette = "openspec/changes/example/demo/styles/colors.css"
  with_workspace_app(
    "review-files",
    async fn(root) {
      write_below(root, document, source)
      write_below(root, "openspec/changes/other/design.html", "other")
      write_below(root, "openspec/changes/example/unused.html", "unrelated")
      write_below(
        root,
        "openspec/changes/example/demo/index.html",
        (
          #|<link rel="stylesheet" href="styles/page.css"><img src='img.png'>
        ),
      )
      write_below(root, sheet, "@import url(\"theme.css\");")
      write_below(root, theme, "@import url( colors.css );")
      write_below(root, palette, "body { background: url('../img.png'); }")
      write_below(root, "openspec/changes/example/demo/img.png", "sample")
    },
    async fn(app, ws, root) {
      let request : @app.ReadReviewFiles = {
        workspace: ws,
        document,
        revision: @text.fingerprint(@text.document_text(source)).as_str(),
        snapshot: None,
      }
      let read = async fn(req : @app.ReadReviewFiles) -> @app.ReviewFiles {
        @json.from_json(
          app.call(@app.read_review_files.name(), @json.to_json(req)),
        )
      }
      let manifest = read(request)
      let packet : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws.to_json()),
      )
      guard packet.items.iter().find_first(item => item.slug == "example")
        is Some(item) &&
        item.packet.documents[0].review is Some(review) else {
        fail("no packet snapshot")
      }
      assert_eq(review.snapshot, Some(manifest.snapshot))
      assert_eq(manifest.files.length(), 5)
      assert_true(manifest.files.iter().all(f => f.content is None))
      assert_eq(
        manifest.links.iter().filter(l => l.problem is Some(_)).count(),
        3,
      )
      assert_true(
        manifest.links
        .iter()
        .any(l => {
          l.from_path == palette &&
          l.target == Some("openspec/changes/example/demo/img.png")
        }),
      )
      assert_true(manifest.links.iter().any(l => l.description == "Sample"))
      let pinned = { ..request, snapshot: Some(manifest.snapshot), }
      let preview = read(pinned)
      assert_true(preview.files.iter().all(f => f.content is Some(_)))
      write_below(root, "openspec/changes/example/deleted.png", "new image")
      let stale = try {
        ignore(read({ ..request, snapshot: review.snapshot, }))
        false
      } catch {
        Refusal(_) => true
        _ => false
      }
      assert_true(stale)
      let refreshed = read(request)
      let pinned = { ..request, snapshot: Some(refreshed.snapshot), }
      write_below(root, palette, "body { color: blue; }")
      let refused = try {
        ignore(read(pinned))
        false
      } catch {
        Refusal(_) => true
        _ => false
      }
      assert_true(refused)
      assert_true(read(request).snapshot != manifest.snapshot)
      write_below(root, document, "# New revision")
      let old = try {
        ignore(read(request))
        false
      } catch {
        Refusal(_) => true
        _ => false
      }
      assert_true(old)
    },
  )
}

///|
async test "review keeps valid files when a linked folder crosses changes or a file is too large" {
  let document = "openspec/changes/sample/proposal.md"
  let source =
    #|[Large](large.png) [Cross change](alias/view.png) [Visible](local.png)
  with_workspace_app(
    "review-limits",
    async fn(root) {
      write_below(root, document, source)
      write_below(root, "openspec/changes/other/view.png", "different change")
      write_below(
        root,
        "openspec/changes/sample/large.png",
        "x".repeat(max_review_bytes),
      )
      write_below(root, "openspec/changes/sample/local.png", "local")
      let changes = below(below(root, "openspec"), "changes")
      @fs.symlink(
        target=below(changes, "other"),
        below(below(changes, "sample"), "alias"),
      )
    },
    async fn(app, ws, _) {
      let request : @app.ReadReviewFiles = {
        workspace: ws,
        document,
        revision: @text.fingerprint(@text.document_text(source)).as_str(),
        snapshot: None,
      }
      let manifest : @app.ReviewFiles = @json.from_json(
        app.call(@app.read_review_files.name(), @json.to_json(request)),
      )
      assert_eq(manifest.files.length(), 1)
      assert_eq(manifest.files[0].path, "openspec/changes/sample/local.png")
      assert_eq(
        manifest.links.iter().filter(link => link.problem is Some(_)).count(),
        2,
      )
    },
  )
}
