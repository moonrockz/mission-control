///|
let import_proposal_path = "openspec/changes/calendar-reminders/proposal.md"

///|
let import_product_path = "kb/calendar/calendar-reminders.md"

///|
let import_fields : @app.IssueImport = {
  comparison: "",
  bundle: "kb/calendar",
  purpose: "Never miss a reminder.",
  scope: "Email only. Exclude SMS.",
  producer: "pm:maya",
}

///|
priv struct ImportCase {
  app : App
  ws : ResolvedWorkspace
  record : Tracked
  row : @app.IssuePlanRow
  dir : String
}

///|
async fn with_issue_import_case(run : async (ImportCase) -> Unit) -> Unit {
  with_product_test_app(
    async fn(dir, _) {
      write_below(
        dir, "kb/calendar/index.md", "---\nokf_version: \"0.3\"\ntitle: Calendar\n---\n",
      )
      write_below(
        dir, import_proposal_path, "## Why\n\nMissed alerts.\n\n## What Changes\n\nEmail reminders.\n",
      )
      write_below(
        dir, "openspec/changes/calendar-reminders/tasks.md", "- [ ] Test alerts.\n",
      )
    },
    async fn(app, target, dir, _) {
      let app = app.with_claude_fixture_host()
      make_private_folder(app.folder.path())
      guard app.resolve_sync_workspace(target) is Ok(ws) else {
        fail("workspace")
      }
      let source : @app.WorkSource = Issue({
        node_id: "I_PRIVATE_42",
        title: "Reminders",
        state: "open",
        url: "https://github.com/example/calendar/issues/42",
      })
      let id = source_id(target, source)
      let record : Tracked = {
        schema: 1,
        target,
        id,
        source,
        observed_at: (app.now)(),
        promotion: None,
        delivery: None,
      }
      app.save_work(record)
      let row = app.issue_row(
        ws,
        record,
        Some({
          target,
          item: id,
          slug: "calendar-reminders",
          receipt: None,
          pending: None,
        }),
      )
      run({ app, ws, record, row, dir, })
    },
  )
}

///|
async fn ImportCase::refresh(self : ImportCase) -> ImportCase {
  let record = self.app.issue_record(self.ws, self.record.id)
  let row = self.app.issue_row(
    self.ws,
    record,
    Some({
      target: record.target,
      item: record.id,
      slug: "calendar-reminders",
      receipt: None,
      pending: None,
    }),
  )
  { ..self, record, row, }
}

///|
async fn ImportCase::submit(
  self : ImportCase,
  edit : @app.IssueEdit,
  apply~ : Bool = true,
) -> Result[String, String] {
  let locked = self.app.with_intent_sync_locks([self.ws.root], async fn() -> Result[
    String,
    String,
  ] noraise {
    Ok(self.app.issue_import(self.ws, self.record, self.row, edit, apply)) catch {
      Refusal(reason) => Err(reason)
    }
  })
  match locked {
    Ok(reply) => reply
    Err(reason) => fail(reason)
  }
}

///|
async test "linked Draft import previews exact bytes and resumes after a failed index write" {
  with_issue_import_case(async fn(c) {
    let file = below(c.dir, import_product_path)
    let edit = @app.IssueEdit::Import(import_fields)
    guard c.submit(edit, apply=false) is Ok(preview) else { fail("preview") }
    let before = c.refresh()
    let exists = @fs.exists(file)
    @expect.expect_all(s => {
      s.expect(exists).to_be_false()
      s.expect(before.record.promotion is None).to_be_true()
      s.expect(preview.contains("status: Draft\n")).to_be_true()
      s.expect(preview.contains("x-intent-sync:")).to_be_true()
      s.expect(preview.contains(c.record.source.url())).to_be_true()
      for
        private_text in [
          "I_PRIVATE_42",
          c.record.source.title(),
          c.record.id.to_string(),
          import_fields.producer,
          c.dir,
        ] {
        s.expect(preview.contains(private_text)).to_be_false()
      }
    })
    c.app.intent_sync_fail_write_path.val = Some("intent-sync-links.jsonl")
    @expect.expect(c.submit(edit) is Err(_)).to_be_true()
    c.app.intent_sync_fail_write_path.val = None
    let pending = c.refresh()
    guard pending.record.promotion is Some(saved) && !saved.view.complete else {
      fail("missing reservation")
    }
    @expect.expect(@fs.exists(file)).to_be_false()
    let query : @app.ShowLedgerDiscoveryRequest = {
      project: c.record.target.project,
      discovery_id: saved.view.discovery,
    }
    guard c.app.show_ledger_discovery(query) is Ready(detail~) else {
      fail("Discovery")
    }
    write_below(c.dir, import_product_path, "another author")
    @expect.expect(pending.submit(edit) is Err(_)).to_be_true()
    @expect.expect(@fs.read_file(file).text()).to_equal("another author")
    @fs.remove(file)
    @expect.expect(pending.submit(edit)).to_equal(Ok(preview))
    let done = c.refresh()
    @expect.expect(done.submit(edit)).to_equal(Ok(preview))
    guard c.app.show_ledger_discovery(query) is Ready(detail=again) else {
      fail("Discovery after retry")
    }
    guard c.app.intent_sync_status({ workspace: c.ws.ws_ref, item: None, })
      is Status(items~, ..) else {
      fail("status")
    }
    let actual = @fs.read_file(file).text()
    let proposal = @fs.read_file(below(c.dir, import_proposal_path)).text()
    @expect.expect_all(s => {
      s.expect(actual).to_equal(preview)
      s.expect(Some(proposal)).to_equal(c.row.proposal)
      s.expect(done.record.promotion.unwrap().view.complete).to_be_true()
      s.expect(done.row.drift).to_be_false()
      s.expect(done.row.ready).to_be_false()
      s
      .expect(again.freshness.local_sequence)
      .to_equal(detail.freshness.local_sequence)
      s.expect(items.length()).to_equal(1)
      s.expect(items[0].drift is InSync).to_be_true()
    })
  })
}

///|
async test "linked Draft reconcile guards both inputs, retains the reservation and leaves the proposal intact" {
  with_issue_import_case(async fn(c) {
    guard c.submit(Import(import_fields)) is Ok(original) else {
      fail("import")
    }
    let file = below(c.dir, import_product_path)
    let ready = original.replace(
        old="status: Draft",
        new="status: Ready\nx-owner: calendar",
      ) +
      "\n## Notes\n\nRetain this.\n"
    write_below(c.dir, import_product_path, ready)
    let expanded = c.row.proposal.unwrap() + "\nInclude SMS.\n"
    write_below(c.dir, import_proposal_path, expanded)
    let current = c.refresh()
    @expect.expect(current.row.drift).to_be_true()
    let edit = @app.IssueEdit::Reconcile({
      ..import_fields,
      scope: "Keep email only. Still exclude SMS.",
    })
    guard current.submit(edit, apply=false) is Ok(preview) else {
      fail("reconcile preview")
    }
    @expect.expect(@fs.read_file(file).text()).to_equal(ready)
    for
      (path, text) in [
        (import_product_path, ready),
        (import_proposal_path, expanded),
      ] {
      let changed = text.replace_all(old="\n", new="\r\n")
      c.app.intent_sync_before_publish_hook.val = Some(async fn(_) noraise {
        write_below(c.dir, path, changed) catch {
          _ => ()
        }
      })
      @expect.expect(current.submit(edit) is Err(_)).to_be_true()
      c.app.intent_sync_before_publish_hook.val = None
      @expect.expect(@fs.read_file(below(c.dir, path)).text()).to_equal(changed)
      @expect.expect(current.submit(edit) is Err(_)).to_be_true()
      write_below(c.dir, path, text)
    }
    @expect.expect(current.submit(edit)).to_equal(Ok(preview))
    let after = c.refresh()
    let actual = @fs.read_file(file).text()
    let proposal = @fs.read_file(below(c.dir, import_proposal_path)).text()
    @expect.expect_all(s => {
      s.expect(actual).to_equal(preview)
      s.expect(actual.contains("status: Draft\nx-owner: calendar")).to_be_true()
      s.expect(actual.contains("Retain this.")).to_be_true()
      s.expect(actual.contains("Still exclude SMS.")).to_be_true()
      s.expect(proposal).to_equal(expanded)
      s.expect(after.row.drift).to_be_false()
      s
      .expect(after.record.promotion.unwrap().view)
      .to_equal(current.record.promotion.unwrap().view)
      s.expect(after.record.promotion.unwrap().draft).to_equal(original)
    })
  })
}

///|
async test "linked Draft refuses occupied, non-writable and conflicting destinations before reservation" {
  with_issue_import_case(async fn(c) {
    let edit = @app.IssueEdit::Import(import_fields)
    for
      bad in [
        { ..import_fields, bundle: "kb/missing", },
        { ..import_fields, purpose: " ", },
        { ..import_fields, scope: "", },
        { ..import_fields, scope: "A\n## Source\n\nB", },
      ] {
      @expect.expect(c.submit(Import(bad)) is Err(_)).to_be_true()
    }
    guard c.submit(edit, apply=false) is Ok(preview) else { fail("preview") }
    write_below(c.dir, import_product_path, preview)
    @expect.expect(c.submit(edit) is Err(_)).to_be_true()
    @fs.remove(below(c.dir, import_product_path))
    write_below(c.dir, "kb/calendar/other.md", preview)
    @expect.expect(c.submit(edit) is Err(_)).to_be_true()
    @expect.expect(c.refresh().record.promotion is None).to_be_true()
    @expect.expect(@fs.exists(below(c.dir, import_product_path))).to_be_false()
  })
}

///|
async test "linked import does not take over an existing scripted promotion" {
  with_issue_import_case(async fn(c) {
    let scripted : @app.PromoteItem = {
      item: c.record.id,
      slug: c.row.slug.unwrap(),
      bundle: import_fields.bundle,
      title: None,
      producer: @app.WireProducerRef(import_fields.producer),
      rationale: @app.WireRationale(import_fields.purpose),
    }
    guard c.app.promote_work(c.ws, scripted, None)
      is Items([{ promotion: Some(plan), .. }]) &&
      plan.preview is Some(markdown) else {
      fail("scripted promotion preview")
    }
    let save = c.app.promote_work(c.ws, scripted, Some(plan.digest))
    @expect.expect(save is Items(_)).to_be_true()
    let current = c.refresh()
    @expect.expect(current.submit(Import(import_fields)) is Err(_)).to_be_true()
    @expect.expect(current.submit(Reconcile(import_fields)) is Err(_)).to_be_true()
    let again = c.app.promote_work(c.ws, scripted, Some(plan.digest))
    let actual = @fs.read_file(below(c.dir, import_product_path)).text()
    @expect.expect_all(s => {
      s.expect(again is Items(_)).to_be_true()
      s.expect(actual).to_equal(markdown)
      s.expect(actual.contains("x-intent-sync:")).to_be_false()
      s.expect(actual.contains("## Scope")).to_be_false()
      s.expect(actual.contains(c.record.source.title())).to_be_true()
    })
  })
}
