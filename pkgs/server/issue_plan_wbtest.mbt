///|
async fn ImportCase::plan(
  self : ImportCase,
  action : @app.IssuePlanAction,
) -> @app.IssuePlanReply raise Refusal {
  self.app.issue_plan({ target: self.record.target, action, })
}

///|
async fn ImportCase::confirmed(
  self : ImportCase,
  edit : @app.IssueEdit,
) -> @app.IssuePlanRow raise Refusal {
  let id = self.record.id
  let preview = self.plan(Preview(id, edit))
  self.plan(Confirm(id, edit, preview.stamp)).rows[0]
}

///|
async fn ImportCase::denied(
  self : ImportCase,
  action : @app.IssuePlanAction,
) -> Bool noraise {
  ignore(self.plan(action)) catch {
    Refusal(_) => return true
  }
  false
}

///|
async test "issue plan keeps a single existing proposal through Draft review, Ready and handoff" {
  with_issue_import_case(async fn(c) {
    let id = c.record.id
    let opened = c.plan(Open(id))
    @expect.expect(opened.candidates.contains("calendar-reminders")).to_be_true()
    let linked = c.confirmed(Link("calendar-reminders"))
    @expect.expect(linked.tasks_total).to_equal(1)
    let draft = c.confirmed(
      Import({ ..import_fields, comparison: linked.comparison, }),
    )
    @expect.expect(draft.ready || draft.drift).to_be_false()
    @expect.expect(c.denied(Preview(id, MarkReady("pm:maya")))).to_be_true()
    let first = c.confirmed(Review("pm:maya"))
    @expect.expect(first.work.promotion.unwrap().current_revision).to_equal(
      Some(1),
    )
    let ready = c.confirmed(MarkReady("pm:maya"))
    @expect.expect(ready.ready && !ready.handed_off).to_be_true()
    let handoff : @app.IssueEdit = Handoff({
      revision: 2,
      producer: "pm:maya",
      evidence: "review:calendar",
      checks: ["test", "lint"],
    })
    @expect.expect(c.denied(Preview(id, handoff))).to_be_true()
    ignore(c.confirmed(Review("pm:maya")))
    let bound = c.confirmed(handoff)
    @expect.expect(bound.handed_off).to_be_true()
    @expect.expect(bound.proposal).to_equal(linked.proposal)
    let tasks = "openspec/changes/calendar-reminders/tasks.md"
    write_below(c.dir, tasks, "- [x] Test alerts.\n")
    let updated = c.plan(Open(id)).rows[0]
    @expect.expect(updated.tasks_done).to_equal(1)
    @expect.expect(updated.handed_off && !updated.drift).to_be_true()
    write_below(c.dir, tasks, "- [x] Send SMS too.\n")
    @expect.expect(c.plan(Open(id)).rows[0].drift).to_be_true()
    @expect.expect(c.plan(List).rows.length()).to_equal(1)
    @expect.expect(c.denied(Preview(id, Link("another-change")))).to_be_true()
  })
}

///|
async test "issue plan creates exclusively and refuses changed approval or duplicate materialization" {
  with_issue_import_case(async fn(c) {
    let id = c.record.id
    let fields : @app.IssueProposal = {
      slug: "morning-alerts",
      why: "Missed alerts",
      changes: "Remind me earlier",
      examples: "Before work",
      questions: "Timezone?",
    }
    let edit : @app.IssueEdit = CreateProposal(fields)
    let preview = c.plan(Preview(id, edit))
    @expect.expect(
      c.denied(
        Confirm(
          id,
          CreateProposal({ ..fields, why: "Different", }),
          preview.stamp,
        ),
      ),
    ).to_be_true()
    @expect.expect(
      c.denied(
        Preview(id, CreateProposal({ ..fields, slug: "calendar-reminders", })),
      ),
    ).to_be_true()
    let saved = c.plan(Confirm(id, edit, preview.stamp)).rows[0]
    @expect.expect(saved.purpose).to_equal(fields.why)
    @expect.expect(saved.scope).to_equal(fields.changes)
    @expect.expect(saved.proposal.unwrap().contains("I_PRIVATE_42")).to_be_false()
    @expect.expect(c.plan(Confirm(id, edit, preview.stamp)).rows[0]).to_equal(
      saved,
    )
    @expect.expect(c.denied(Preview(id, Link("calendar-reminders")))).to_be_true()
    @expect.expect(c.plan(List).rows[0].followed).to_be_false()
  })
}

///|
async test "issue plan rejects stale proposal previews and ignores changed connection approvals" {
  with_issue_import_case(async fn(c) {
    let id = c.record.id
    let edit : @app.IssueEdit = Link("calendar-reminders")
    let preview = c.plan(Preview(id, edit))
    let context : @app.IssueContext = {
      decision: Related,
      candidate: "calendar-reminders",
      excerpt: "",
    }
    let prefs = c.app.claude_preferences(ReadPreferences)
    let sub = c.app.claude_preferences(SaveMethod(Subscription, prefs.revision))
    let offer = c.plan(Sources(id, context))
    @expect.expect(offer.guided && offer.sources.length() == 3).to_be_true()
    @expect.expect(c.denied(Suggest(id, context, offer.stamp))).to_be_true()
    let api = c.app.claude_preferences(SaveMethod(ApiKey, sub.revision))
    ignore(c.app.claude_preferences(SaveMethod(Subscription, api.revision)))
    @expect.expect(c.denied(Recheck(id, context, offer.stamp))).to_be_true()
    let next = c.plan(Sources(id, context))
    write_below(c.dir, import_proposal_path, "## Why\n\nLater.\n")
    @expect.expect(c.denied(Confirm(id, edit, preview.stamp))).to_be_true()
    @expect.expect(c.denied(Recheck(id, context, next.stamp))).to_be_true()
    let followed = c.plan(Follow(id, true)).rows[0]
    @expect.expect(followed.followed).to_be_true()
    @expect.expect(c.plan(Follow(id, false)).rows[0].followed).to_be_false()
  })
}

///|
async test "comparison must predate editing and cannot accept a later exclusion" {
  with_issue_import_case(async fn(c) {
    let linked = c.confirmed(Link("calendar-reminders"))
    let draft = c.confirmed(
      Import({ ..import_fields, comparison: linked.comparison, }),
    )
    let updated = draft.product
      .unwrap()
      .replace(old="Exclude SMS.", new="Exclude SMS and push alerts.")
    write_below(c.dir, import_product_path, updated)
    let edit : @app.IssueEdit = Reconcile({
      ..import_fields,
      comparison: draft.comparison,
    })
    @expect.expect(c.denied(Preview(c.record.id, edit))).to_be_true()
    @expect.expect(c.plan(Open(c.record.id)).rows[0].product).to_equal(
      Some(updated),
    )
  })
}

///|
async test "guided issue sources mask private references and bind unselected candidate revisions" {
  with_issue_import_case(async fn(c) {
    let prefs = c.app.claude_preferences(ReadPreferences)
    ignore(c.app.claude_preferences(SaveMethod(Subscription, prefs.revision)))
    let id = c.record.id
    let context : @app.IssueContext = {
      decision: Related,
      candidate: "calendar-reminders",
      excerpt: "/home/test/private.md I_PRIVATE_42 #27 someone@example.com\nRepair C:budget.md\nSee \"/home/team/Trip Documents/Final report.md\"",
    }
    let source = "## Why\n\nSee C:\\\\Projects\\\\Secret.md\n\n## What Changes\n\nKeep the reminder.\n"
    write_below(c.dir, import_proposal_path, source)
    let offer = c.plan(Sources(id, context))
    let transfer = @app.issue_handoff(offer, Related, "")
    let native = issue_input(Related, offer.sources).prompt.stringify()
    for
      needle in [
        "Secret.md", "private.md", "budget.md", "report.md", "Documents", "I_PRIVATE_42",
        "#27", "someone@example.com",
      ] {
      @expect.expect(transfer.contains(needle) || native.contains(needle)).to_be_false()
    }
    write_below(
      c.dir,
      import_proposal_path,
      source + "\n## Examples\n\nNew exclusion.\n",
    )
    @expect.expect(c.denied(Recheck(id, context, offer.stamp))).to_be_true()
  })
}

///|
async test "both issue routes retire consent after observed access loss even after restoration" {
  with_issue_import_case(async fn(c) {
    let id = c.record.id
    let context : @app.IssueContext = {
      decision: Draft,
      candidate: "",
      excerpt: "",
    }
    for choice in [@app.ClaudeMethod::ApiKey, Subscription] {
      let saved = c.app.claude_preferences(ReadPreferences)
      ignore(c.app.claude_preferences(SaveMethod(choice, saved.revision)))
      let offer = c.plan(Sources(id, context))
      let check : @app.IssuePlanAction = Recheck(id, context, offer.stamp)
      ignore(c.plan(check))
      c.app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        c.ws.ws_ref.workspace.to_string(),
      ])
      let denied = c.denied(check)
      c.app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
      @expect.expect(denied).to_be_true()
      @expect.expect(c.denied(check)).to_be_true()
    }
  })
}

///|
async test "missing index cannot hide a linked Product Intent past the discovery limit" {
  with_issue_import_case(async fn(c) {
    let id = c.record.id
    let link : @app.IssueEdit = Link("calendar-reminders")
    let approval = c.plan(Preview(id, link))
    guard c.submit(Import(import_fields), apply=false) is Ok(draft) else {
      fail("preview")
    }
    for i in 0..<max_product_scan_files {
      write_below(c.dir, "note-\{i}.md", "Ordinary note")
    }
    write_below(c.dir, import_product_path, draft)
    @expect.expect(c.denied(Confirm(id, link, approval.stamp))).to_be_true()
    @expect.expect(c.app.issue_links(c.ws.ws_ref).is_empty()).to_be_true()
    @expect.expect(c.denied(Preview(id, link))).to_be_true()
  })
}
