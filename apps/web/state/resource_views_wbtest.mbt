// Unit tests for resource view loading, pairing, retry-once, workspace reload
// preservation, composer transition, mounted docs, and UI-5 notices (Tasks 8.1, 8.4, 8.5).

///|
fn valid_proposal_reply(
  text : String,
  path~ : String = proposal_path,
  problems~ : ReadOnlyArray[@app.WireViewProblem] = [],
) -> @app.ResourceViewReply {
  let doc = @text.document_text(text)
  let fp = @text.fingerprint(doc).as_str()
  let len = doc.length()
  let impact_start = text.find("## Impact").unwrap_or(0)
  {
    subject: Unbound(at=InWorkspace(path~)),
    fingerprint: fp,
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Add thing"),
        selector: TextSpan(start=0, end=len),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("Impact"),
        selector: TextSpan(start=impact_start, end=len),
      },
    ],
    facts: [
      {
        target: Part(key="0.0"),
        key: "type",
        value: "Impact",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems,
  }
}

///|
test "Structured mode pairs text and view on equal fingerprint and retries once on mismatch" {
  let (view, ws) = comments_view()
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_resource_view")))
  assert_eq(view.model.structured_view_state(), FallbackOnly)

  // First attempt: mismatched fingerprint -> drops neither card, retries both once.
  view.reply_text(proposal_text)
  let stale = valid_proposal_reply("# Different text\n\n## Impact\n\nOld.\n")
  view.reply("read_resource_view", stale)
  assert_eq(view.model.structured_view_state(), FallbackOnly)
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_resource_view")))

  // Second attempt: still mismatched -> stops retrying and shows nothing from view.
  view.reply_text(proposal_text)
  view.reply("read_resource_view", stale)
  assert_eq(view.model.structured_view_state(), FallbackOnly)
  assert_false(view.waiting().contains(@app.wire_name("read_resource_view")))

  // Workspace reload clears retry flag and requests again; matching reply pairs cleanly.
  view.send(IntentListed(ws, comments_intent(ws)))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_resource_view")))
  view.reply_text(proposal_text)
  view.reply("read_resource_view", valid_proposal_reply(proposal_text))
  guard view.model.structured_view_state() is Paired(pair) else {
    fail("expected Paired state after matching fingerprints")
  }
  assert_eq(pair.view.is_current(@text.fingerprint(pair.text)), true)
  assert_eq(pair.problems, [])
}

///|
test "workspace reload and refused write keep the last valid pair and open card composer" {
  let (view, ws) = comments_view()
  view.reply_text(proposal_text)
  view.reply("read_resource_view", valid_proposal_reply(proposal_text))
  guard view.model.structured_view_state() is Paired(initial_pair) else {
    fail("expected initial Paired state")
  }
  // Open composer on part-0.0 and type a draft.
  view.send(CommentActionTaken(CardComposerOpened("part-0.0")))
  view.send(CommentActionTaken(NewCommentTyped("Check impact carefully")))
  assert_eq(view.model.card_composer().map(c => c.0), Some("part-0.0"))

  // Workspace reload (IntentListed): pair AND open composer stay on screen while reloading!
  view.send(IntentListed(ws, comments_intent(ws)))
  assert_eq(view.model.structured_view_state(), Paired(initial_pair))
  assert_eq(view.model.card_composer().map(c => c.0), Some("part-0.0"))
  assert_eq(view.model.comments.drafts.document, "Check impact carefully")
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_resource_view")))

  // Complete reload with same document -> composer still open!
  view.reply_text(proposal_text)
  view.reply("read_resource_view", valid_proposal_reply(proposal_text))
  assert_eq(view.model.card_composer().map(c => c.0), Some("part-0.0"))

  // Refused comment write also reloads text+view while keeping the last pair.
  view.send(CommentActionTaken(NewCommentSubmitted))
  view.refuse("add_comment", "file changed")
  assert_eq(view.model.structured_view_state(), Paired(initial_pair))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_resource_view")))
}

///|
test "InputNotUsed keeps the pair and notice; NoOutline, refusal, decode failure, and view invariant violation drop pair and close composer keeping draft" {
  let (view, ws) = comments_view()
  view.reply_text(proposal_text)
  let with_input_problem = valid_proposal_reply(proposal_text, problems=[
    InputNotUsed(path="openspec/ears.yaml", reason="invalid lexicon YAML"),
  ])
  view.reply("read_resource_view", with_input_problem)
  guard view.model.structured_view_state() is Paired(pair) else {
    fail("InputNotUsed must keep the Paired view")
  }
  assert_eq(pair.problems.length(), 1)
  guard pair.input_notice() is Some(notice) else {
    fail("expected input_notice for InputNotUsed")
  }
  assert_true(notice.message().contains("openspec/ears.yaml"))

  // Open composer and type draft; then receive NoOutline -> drops pair, closes composer, keeps draft!
  view.send(CommentActionTaken(CardComposerOpened("part-0.0")))
  view.send(CommentActionTaken(NewCommentTyped("Keep my draft")))
  view.send(IntentListed(ws, comments_intent(ws)))
  view.reply_text(proposal_text)
  let no_outline : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path=proposal_path)),
    fingerprint: @text.fingerprint(@text.document_text(proposal_text)).as_str(),
    parts: [],
    facts: [],
    problems: [NoOutline(reason="invalid frontmatter YAML")],
  }
  view.reply("read_resource_view", no_outline)
  assert_eq(
    view.model.structured_view_state(),
    FallbackWithNotice(OutlineUnavailable("invalid frontmatter YAML")),
  )
  assert_eq(view.model.card_composer(), None)
  assert_eq(view.model.comments.drafts.document, "Keep my draft")

  // Refusal -> FallbackWithNotice(ViewUnavailable(server message)).
  view.send(IntentListed(ws, comments_intent(ws)))
  view.reply_text(proposal_text)
  view.refuse("read_resource_view", "file was removed")
  assert_eq(
    view.model.structured_view_state(),
    FallbackWithNotice(ViewUnavailable("file was removed")),
  )

  // Decode failure (part key `0..1`) -> ReloadRequired ("load the page again").
  view.send(IntentListed(ws, comments_intent(ws)))
  view.reply_text(proposal_text)
  let bad_key_json = "{\"subject\":{\"Unbound\":{\"at\":{\"InWorkspace\":{\"path\":\"\{proposal_path}\"}}}},\"fingerprint\":\"fnv1a64:0000000000000000\",\"parts\":[{\"key\":\"0..1\",\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":1}}}],\"facts\":[],\"problems\":[]}"
  (view.take("read_resource_view").success)(bad_key_json)
  match view.model.structured_view_state() {
    FallbackWithNotice(ReloadRequired(_) as n) =>
      assert_true(n.message().to_lower().contains("load the page again"))
    other => fail("expected ReloadRequired, got \{@debug.to_string(other)}")
  }

  // View invariant error (text `"x"` with part range 0..2) -> ClassificationUnavailable.
  view.send(IntentListed(ws, comments_intent(ws)))
  let x_text = "x"
  let x_fp = @text.fingerprint(@text.document_text(x_text)).as_str()
  view.reply_text(x_text)
  let oob_reply : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path=proposal_path)),
    fingerprint: x_fp,
    parts: [
      {
        key: "0",
        kind: Paragraph,
        title: None,
        selector: TextSpan(start=0, end=2),
      },
    ],
    facts: [],
    problems: [],
  }
  view.reply("read_resource_view", oob_reply)
  match view.model.structured_view_state() {
    FallbackWithNotice(ClassificationUnavailable(_) as n) =>
      assert_true(
        n.message().to_lower().contains("classification is not available"),
      )
    other =>
      fail("expected ClassificationUnavailable, got \{@debug.to_string(other)}")
  }
}

///|
test "mounted document sends no read_resource_view command and shows no notice" {
  let (view, workspace) = comments_view()
  view.reply_text(proposal_text)
  view.reply("read_resource_view", valid_proposal_reply(proposal_text))
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.reply("list_workspace_knowledge", kb_fixture(workspace))
  view.send(LiveKbDocOpened("remote"))
  assert_false(view.waiting().contains(@app.wire_name("read_resource_view")))
  assert_false(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_eq(view.model.structured_view_state(), FallbackOnly)
}

///|
test "the composer of Source mode stays open when the structured view comes or goes" {
  let (view, ws) = comments_view()
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  let open_text = () => view.model.range_composer().map(at => at.1.text)
  // The view comes after the user opened the composer.
  view.reply("read_resource_view", valid_proposal_reply(proposal_text))
  assert_true(view.model.structured_view_state() is Paired(_))
  assert_eq(open_text(), Some("Is this floor too strict?"))
  // A view that the page asked for in Structured mode can end after the change to Source.
  view.send(ReadModeChosen(Structured))
  view.send(IntentListed(ws, comments_intent(ws)))
  view.reply_text(proposal_text)
  view.send(ReadModeChosen(Source))
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  view.refuse("read_resource_view", "The view is not available.")
  assert_true(view.model.structured_view_state() is FallbackWithNotice(_))
  assert_eq(open_text(), Some("Is this floor too strict?"))
}
