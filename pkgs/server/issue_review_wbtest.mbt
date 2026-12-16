///|
async fn with_issue_review(
  run : async (App, ResolvedWorkspace, Tracked, IssueConnection) -> Unit,
) -> Unit {
  with_issue_import_case(async fn(c) {
    let link : IssueConnection = {
      target: c.record.target,
      item: c.record.id,
      slug: c.row.slug.unwrap(),
      receipt: None,
      pending: None,
    }
    write_private(
      c.app.folder.file(link.filename()),
      ToJson::to_json(link).stringify(),
    )
    guard c.submit(Import(import_fields)) is Ok(_) else { fail("import") }
    run(c.app, c.ws, c.refresh().record, link)
  })
}

///|
async fn refused_issue_review(
  app : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  row : @app.IssuePlanRow,
  edit : @app.IssueEdit,
) -> Bool noraise {
  let preview = app.issue_review(ws, record, row, edit, false) catch {
    Refusal(_) => return true
  }
  ignore(app.issue_review(ws, record, row, edit, true, approved=Some(preview))) catch {
    Refusal(_) => return true
  }
  false
}

///|
async test "issue review records a Draft once and binds the existing change only after a separate Ready review" {
  with_issue_review(async fn(app, ws, record, link) {
    let p = record.promotion.unwrap()
    let file = ws.root.child(p.view.path).to_string()
    let proposal = ws.root.child(import_proposal_path).to_string()
    let tasks = ws.root
      .child("openspec/changes/" + link.slug + "/tasks.md")
      .to_string()
    let initial_tasks = @fs.read_file(tasks).text()
    let row = app.issue_row(ws, record, Some(link))
    let review : @app.IssueEdit = Review("pm:maya")
    let input : @app.IssueHandoff = {
      revision: 2,
      producer: "pm:maya",
      evidence: "review:calendar",
      checks: ["test", "lint"],
    }
    let show : @app.ShowLedgerDiscoveryRequest = {
      project: record.target.project,
      discovery_id: p.view.discovery,
    }
    let preview = app.issue_review(ws, record, row, review, false)
    guard app.show_ledger_discovery(show) is Ready(detail=before) else {
      fail("preview")
    }
    ignore(app.issue_review(ws, record, row, review, true))
    ignore(app.issue_review(ws, record, row, review, true))
    let draft = app.issue_row(ws, record, Some(link))
    let denied = refused_issue_review(
      app,
      ws,
      record,
      draft,
      Handoff({ ..input, revision: 1, }),
    )
    guard app.show_ledger_discovery(show) is Ready(detail=first) else {
      fail("Draft review")
    }
    let initial = @fs.read_file(file).text()
    @expect.expect_all(s => {
      s.expect(preview.contains(import_fields.purpose)).to_be_true()
      s.expect(before.revisions.length()).to_equal(0)
      s.expect(first.revisions.length()).to_equal(1)
      s.expect(first.revisions[0].status is Draft).to_be_true()
      s.expect(first.handoffs.length()).to_equal(0)
      s.expect(denied).to_be_true()
      s.expect(initial).to_equal(p.draft)
    })
    let ready = initial.replace(
      old="\nstatus: Draft\n",
      new="\nstatus: Ready\n",
    )
    @fs.write_file(file, ready, create_mode=CreateOrTruncate)
    let changed = app.issue_row(ws, record, Some(link))
    ignore(app.issue_review(ws, record, changed, review, true))
    let selected = app.issue_row(ws, record, Some(link))
    let confirm = app.issue_review(ws, record, selected, Handoff(input), false)
    guard app.show_ledger_discovery(show) is Ready(detail=checked) else {
      fail("Ready review")
    }
    let mismatch = try {
      ignore(
        app.issue_review(
          ws,
          record,
          selected,
          Handoff(input),
          true,
          approved=Some(confirm + "different workflow"),
        ),
      )
      false
    } catch {
      Refusal(reason) => reason.contains("workflow or handoff changed")
    }
    @expect.expect(mismatch).to_be_true()
    let invalid = [
      { ..input, revision: 1, },
      { ..input, checks: [], },
      { ..input, checks: ["test", "test"], },
      { ..input, evidence: " ", },
      { ..input, producer: "", },
    ]
    for bad in invalid {
      @expect.expect(
        refused_issue_review(app, ws, record, selected, Handoff(bad)),
      ).to_be_true()
    }
    ignore(
      app.issue_review(
        ws,
        record,
        selected,
        Handoff(input),
        true,
        approved=Some(confirm),
      ),
    )
    ignore(
      app.issue_review(
        ws,
        record,
        selected,
        Handoff(input),
        true,
        approved=Some(confirm),
      ),
    )
    let published = app.issue_record(ws, record.id)
    guard published.delivery is Some(d) else { fail("delivery") }
    ignore(
      app.issue_review(
        ws,
        published,
        selected,
        Handoff(input),
        true,
        approved=Some(confirm),
      ),
    )
    // Lose the private binding after the ledger append. Reuse only that approval.
    app.save_work(record)
    let conflict = refused_issue_review(
      app,
      ws,
      record,
      selected,
      Handoff({ ..input, checks: ["other"], }),
    )
    ignore(
      app.issue_review(
        ws,
        record,
        selected,
        Handoff(input),
        true,
        approved=Some(confirm),
      ),
    )
    let recovered = app.issue_record(ws, record.id)
    guard app.show_ledger_discovery(show) is Ready(detail=after) else {
      fail("handoff")
    }
    let product_text = @fs.read_file(file).text()
    let proposal_text = @fs.read_file(proposal).text()
    let task_text = @fs.read_file(tasks).text()
    let names = @fs.readdir(
      ws.root.child("openspec/changes/" + link.slug).to_string(),
      sort=false,
    )
    @expect.expect_all(s => {
      s.expect(confirm.contains("test, lint")).to_be_true()
      s.expect(checked.handoffs.length()).to_equal(0)
      s.expect(after.revisions.length()).to_equal(2)
      s.expect(after.handoffs.length()).to_equal(1)
      s.expect(d.handoff == after.handoffs[0]).to_be_true()
      s.expect(d.handoff.revision.to_int()).to_equal(2)
      s
      .expect(
        d.handoff.evidence_refs.iter().any(e => e.to_string() == input.evidence),
      )
      .to_be_true()
      s.expect(d.published).to_be_true()
      s.expect(d.input.slug).to_equal(link.slug)
      s.expect(d.input.checks).to_equal(input.checks)
      s.expect(conflict).to_be_true()
      s
      .expect(recovered.delivery.map(saved => saved.view().stream))
      .to_equal(Some(d.view().stream))
      s.expect(product_text).to_equal(ready)
      s.expect(Some(proposal_text)).to_equal(row.proposal)
      s.expect(task_text).to_equal(initial_tasks)
      s.expect(names.length()).to_equal(2)
      s.expect(names.contains("proposal.md")).to_be_true()
      s.expect(names.contains("tasks.md")).to_be_true()
    })
  })
}

///|
async test "issue review refuses stale content, stale Discovery selections and a broken workflow without publication" {
  with_issue_review(async fn(app, ws, record, link) {
    let p = record.promotion.unwrap()
    let path = ws.root.child(p.view.path).to_string()
    let proposal = ws.root.child(import_proposal_path).to_string()
    let ready = p.draft.replace(
      old="\nstatus: Draft\n",
      new="\nstatus: Ready\n",
    )
    @fs.write_file(path, ready, create_mode=CreateOrTruncate)
    let row = app.issue_row(ws, record, Some(link))
    ignore(app.issue_review(ws, record, row, Review("pm:maya"), true))
    let current = app.issue_row(ws, record, Some(link))
    let bind : @app.IssueEdit = Handoff({
      revision: 1,
      producer: "pm:maya",
      evidence: "review:calendar",
      checks: ["test"],
    })
    let stale = refused_issue_review(app, ws, record, row, Review("pm:another"))
    @fs.write_file(
      path,
      ready + "\nChanged exclusions.",
      create_mode=CreateOrTruncate,
    )
    let changed = refused_issue_review(app, ws, record, current, bind)
    @fs.write_file(path, ready, create_mode=CreateOrTruncate)
    @fs.write_file(
      proposal,
      row.proposal.unwrap() + "\nAll events.",
      create_mode=CreateOrTruncate,
    )
    let drift = refused_issue_review(app, ws, record, current, bind)
    @fs.write_file(
      proposal,
      row.proposal.unwrap(),
      create_mode=CreateOrTruncate,
    )
    @fs.mkdir(ws.root.child(".mission-control").to_string(), allow_exist=true)
    @fs.write_file(
      ws.root.child(".mission-control/workflow.toml").to_string(),
      "[workflow\n",
      create_mode=CreateOrTruncate,
    )
    let broken = refused_issue_review(app, ws, record, current, bind)
    @fs.write_file(
      ws.root.child(".mission-control/workflow.toml").to_string(),
      "[workflow]\npreset = \"product-lifecycle-v1\"\n",
      create_mode=CreateOrTruncate,
    )
    let missing_artifacts = refused_issue_review(app, ws, record, current, bind)
    let saved = app.issue_record(ws, record.id)
    guard app.show_ledger_discovery({
        project: record.target.project,
        discovery_id: p.view.discovery,
      })
      is Ready(detail~) else {
      fail("Discovery")
    }
    @expect.expect_all(s => {
      s.expect(stale).to_be_true()
      s.expect(changed).to_be_true()
      s.expect(drift).to_be_true()
      s.expect(broken).to_be_true()
      s.expect(missing_artifacts).to_be_true()
      s.expect(detail.revisions.length()).to_equal(1)
      s.expect(detail.handoffs.length()).to_equal(0)
      s.expect(saved.delivery is None).to_be_true()
    })
  })
}

///|
async test "concurrent ledger refinement cannot redirect an issue handoff to another revision" {
  with_issue_review(async fn(app, ws, record, link) {
    let p = record.promotion.unwrap()
    let ready = p.draft.replace(
      old="\nstatus: Draft\n",
      new="\nstatus: Ready\n",
    )
    @fs.write_file(
      ws.root.child(p.view.path).to_string(),
      ready,
      create_mode=CreateOrTruncate,
    )
    let row = app.issue_row(ws, record, Some(link))
    ignore(app.issue_review(ws, record, row, Review("pm:maya"), true))
    let reviewed = app.issue_row(ws, record, Some(link))
    let bind : @app.IssueEdit = Handoff({
      revision: 1,
      producer: "pm:maya",
      evidence: "review:calendar",
      checks: ["test"],
    })
    let denied = @async.with_task_group(group => {
      let binding = group.spawn(() => {
        refused_issue_review(app, ws, record, reviewed, bind)
      })
      guard app.record_ledger_revision({
          project: ws.ws_ref.project,
          workspace: Some(ws.ws_ref),
          discovery_id: p.view.discovery,
          source_ref: @app.WireSourceRef(p.view.path),
          source_digest: None,
          intent_uri: None,
          status: None,
          producer: @app.WireProducerRef("pm:another"),
          rationale: @app.WireRationale("Another review"),
        })
        is Ready(..) else {
        fail("refinement")
      }
      binding.wait()
    })
    let latest = app.issue_record(ws, record.id)
    let detail = app.work_detail(latest, ws)
    let stale = refused_issue_review(app, ws, latest, reviewed, bind)
    @expect.expect_all(s => {
      s.expect(detail.promotion.unwrap().current_revision).to_equal(Some(2))
      s.expect(stale).to_be_true()
      s
      .expect(latest.delivery.map(d => d.handoff.revision.to_int()))
      .to_equal(if denied { None } else { Some(1) })
    })
  })
}

///|
async test "review accepts a reconciled default worktree index with a legacy framework key" {
  with_issue_review(async fn(app, ws, record, link) {
    let multi = { ..ws, workspace_count: 2, }
    let index = app.read_sync_link_index()
    let old = index.entries()[0].link()
    let primary = @intent.WorkspaceKey(multi.sync_workspace_key())
    @expect.expect(primary != old.target_workspace()).to_be_true()
    let reconciled = index.upsert(product_workspace=primary, old)
    guard app.write_sync_link_index(reconciled) is Ok(_) else { fail("index") }
    let row = app.issue_row(multi, record, Some(link))
    ignore(app.issue_review(multi, record, row, Review("pm:maya"), true))
    @expect.expect(app.read_sync_link_index().entries().length()).to_equal(1)
  })
}

///|
async test "an edit to produces under the same workflow name retires the handoff preview" {
  with_issue_review(async fn(app, ws, record, link) {
    let p = record.promotion.unwrap()
    let ready = p.draft.replace(
      old="\nstatus: Draft\n",
      new="\nstatus: Ready\n",
    )
    write_below(ws.root.to_string(), p.view.path, ready)
    let row = app.issue_row(ws, record, Some(link))
    ignore(app.issue_review(ws, record, row, Review("pm:maya"), true))
    let current = app.issue_row(ws, record, Some(link))
    let bind : @app.IssueEdit = Handoff({
      revision: 1,
      producer: "pm:maya",
      evidence: "review:calendar",
      checks: ["test"],
    })
    let workflow =
      #|workflow: calendar-review
      #|title: Calendar review
      #|initial: refine
      #|stages:
      #|  - id: refine
      #|    label: Refine
      #|    produces:
      #|      - kind: proposal
      #|  - id: deliver
      #|    label: Deliver
      #|transitions:
      #|  - { from: refine, to: deliver }
    let root = ws.root.to_string()
    let file = ".mission-control/workflows/calendar.yaml"
    write_below(
      root, ".mission-control/workflow.toml", "preset = \"calendar-review\"\n",
    )
    write_below(root, file, workflow)
    let before = app.issue_review(ws, record, current, bind, false)
    write_below(
      root,
      file,
      workflow.replace(old="kind: proposal", new="kind: design"),
    )
    let after = app.issue_review(ws, record, current, bind, false)
    @expect.expect(before != after).to_be_true()
    let blocked = try {
      ignore(
        app.issue_review(ws, record, current, bind, true, approved=Some(before)),
      )
      false
    } catch {
      Refusal(_) => true
    }
    @expect.expect(blocked).to_be_true()
    @expect.expect(app.issue_record(ws, record.id).delivery is None).to_be_true()
    ignore(
      app.issue_review(ws, record, current, bind, true, approved=Some(after)),
    )
  })
}
