///|
async fn Place::improve(self : Place, args : String) -> @app.ImprovementReport {
  let result = self.run(
    "mission-control improve " + args + " --format jsonl",
    folder="/code/checks",
  )
  guard result.exit == 0 && result.last_record() is Improvement(report) else {
    fail(args + " failed " + result.stderr + result.stdout)
  }
  report
}

///|
async fn Place::browser_improvements(
  self : Place,
  engine : String,
  revision : String,
  plan : String,
  retry~ : Bool = false,
) -> Unit {
  let link = self.given("mission-control web --no-open").link()
  let (status, _, error) = @process.collect_output(
    "node",
    ["launch-browser/improvements.cjs", engine],
    extra_env={
      "MC_WORKBENCH_LINK": "http://127.0.0.1:\{link.port}\{link.target}",
      "MC_LEARNING": revision,
      "MC_PLAN": plan,
      "MC_RULE": replacement(),
      "MC_RETRY": if retry {
        "yes"
      } else {
        "no"
      },
    },
    no_console_window=true,
  )
  guard status == 0 else { fail(hide_secrets(error.text())) }
}

///|
fn improvement_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  let context : Ref[(@app.ProjectId, WorkbenchOwner)?] = Ref(None)
  let selected : Ref[(String, String)?] = Ref(None)
  let outcome : Ref[String?] = Ref(None)
  setup.when0(
    "an agent contributes feedback and a person reviews the outcome",
    () => {
      world.step(place => {
        let payload =
          #|{"request":"agent-note","target":"general","text":"Review-labels","context":"Plan","build":"prior","environment":"desktop"}
        let command = "mission-control tool call contribute_feedback --allow-writes --stdin --format jsonl"
        for _ in 0..<2 {
          let posted = place.run(
            command,
            folder="/code/checks",
            stdin_text=Some(payload),
          )
          @expect.expect(posted.exit, label=posted.stdout + posted.stderr).to_equal(
            0,
          )
        }
        let conflict =
          #|{"request":"agent-note","target":"general","text":"Overwrite"}
        let refused = place.run(
          command,
          folder="/code/checks",
          stdin_text=Some(conflict),
        )
        @expect.expect(refused.exit != 0).to_equal(true)
        let reports = place.improve("overview").feedback.filter(r => {
          r.kind == Observation
        })
        @expect.expect(reports.length()).to_equal(1)
        let note = reports[0]
        @expect.expect(note.title).to_equal("Review-labels")
        @expect.expect(note.get("author")).to_equal(Some("assistant"))
        let claim = place.improve(
            "suggest --request suggestion --claim Readable --evidence " +
            note.id,
          ).feedback
          .iter()
          .find_first(r => r.kind == Claim)
          .unwrap()
        ignore(place.improve("accept --request accept --learning " + claim.id))
        let link = place.improve(
            "link-intent --request link --learning " +
            claim.id +
            " --intent improve-review",
          ).feedback
          .iter()
          .find_first(r => r.kind == IntentLink)
          .unwrap()
        outcome.val = Some(link.id)
        ignore(
          place.improve(
            "assign-feedback --request take --responsible me --item " + link.id,
          ),
        )
        let preview = place.improve(
            "preview-handoff --destination product-team --steps Reopen-Plan --outcomes " +
            link.id,
          ).preview
          .unwrap()
          .to_string()
        let prepared = place.improve(
          "authorize-handoff --request prepare --preview " + preview,
        )
        @expect.expect(prepared.feedback.iter().any(r => r.state == "Prepared")).to_equal(
          true,
        )
        let ready = place.improve(
          "record-delivery --request build --kind build --reference build-1 --revision rev-1 --handoff " +
          preview,
        )
        @expect.expect(ready.feedback.iter().any(r => r.action == Some(Check))).to_equal(
          true,
        )
      })
    },
  )
  setup.then0("the owner can record the return check without a trial", () => {
    world.step(place => {
      let report = place.improve(
        "check-outcome --request result --outcome " +
        outcome.val.unwrap() +
        " --build build-1 --revision rev-1 --environment desktop --evidence check-log --result pass",
      )
      @expect.expect(report.feedback.iter().any(r => r.state == "Verified")).to_equal(
        true,
      )
      @expect.expect(report.rows.iter().any(r => r.kind == Trial)).to_equal(
        false,
      )
      let text = place.given(
        "mission-control improve overview",
        folder="/code/checks",
      )
      @expect.expect(text.stdout.contains("check-log")).to_equal(true)
    })
  })
  setup.given0("an isolated project with a verified improvement owner", () => {
    world.step(place => {
      let owner = WorkbenchOwner()
      context.val = Some((place.start_improvements(owner), owner))
    })
  })
  setup.when0(
    "the reviewer accepts a cited learning and drafts both kinds of plan",
    () => {
      world.step(place => {
        guard context.val is Some((project, owner)) else {
          fail("missing owner")
        }
        let feedback = place.improve(
          "feedback --request note --target work:task-1 --text Repeated-checks",
        )
        let evidence = feedback.rows
          .iter()
          .find_first(r => r.kind == Evidence && r.title == "Repeated-checks")
          .unwrap().id
        let suggestion = place.improve(
          "assist --request group --evidence " + evidence,
        )
        let revision = suggestion.rows
          .iter()
          .find_first(r => r.kind == Learning)
          .unwrap().id
        let refused = place.run(
          "mission-control improve draft --request premature --target work:task-1 --learnings " +
          revision +
          " --change Cooldown --measure Rate",
          folder="/code/checks",
        )
        assert_true(refused.exit != 0)
        ignore(
          place.improve("accept --request reviewed --learning " + revision),
        )
        let independent = place.improve(
          "assist-draft --request independent --target work:task-1 --learnings " +
          revision,
        )
        let row = independent.rows
          .iter()
          .find_first(r => r.kind == Plan && r.parent is None)
          .unwrap()
        owner.grant(project, plan=row.id)
        ignore(
          place.improve(
            "submit --request submit --plan " +
            row.id +
            " --version " +
            row.version.unwrap(),
          ),
        )
        selected.val = Some((revision, row.id))
        if budget_browser() is Some(engine) {
          place.browser_improvements(engine, revision, row.id)
        } else {
          ignore(
            place.improve(
              "draft --request child --target run:parent --learnings " +
              revision +
              " --change Cooldown --measure Rate",
            ),
          )
        }
        let shared = place.improve("overview")
        assert_true(
          shared.rows
          .iter()
          .any(r => {
            r.kind == Plan && r.parent.map(p => p.to_string()) == Some("parent")
          }),
        )
        let text = place.given(
          "mission-control improve overview",
          folder="/code/checks",
        )
        assert_true(
          text.stdout.contains("Child of parent") &&
          text.stdout.contains("Work item task-1"),
        )
      })
    },
  )
  setup.then0(
    "the workbench requires a fresh selection and reports the owner's cancellation",
    () => {
      world.step(place => {
        guard context.val is Some((_, owner)) && selected.val is Some((_, plan)) else {
          fail("missing plan")
        }
        let server = place.server()
        let at = server.call(@app.show_live_run, {
          project: owner.policy.unwrap().project,
          run_id: @app.LiveRunId("alpha"),
        }).summary.created_at.to_int64()
        let request = "preview-trial --plan " +
          plan +
          " --runs alpha,beta --rule \"" +
          replacement() +
          "\" --start \{at} --end \{at+3600000L}"
        let preview = place.improve(request)
        assert_eq(preview.rows.filter(r => r.kind == Impact).length(), 3)
        let id = preview.preview.unwrap().to_string()
        let invalid = place.run(
          "mission-control improve approve-trial --request wrong --preview " +
          "0".repeat(64),
          folder="/code/checks",
        )
        assert_true(invalid.exit != 0)
        let approved = place.improve(
          "approve-trial --request start --preview " + id,
        )
        assert_eq(approved.rows.filter(r => r.kind == Participant).length(), 2)
        assert_false(
          approved.rows
          .iter()
          .any(r => r.kind == Participant && r.title.contains("gamma")),
        )
        let stopped = place.improve(
          "cancel-trial --request cancel --trial " + id,
        )
        assert_eq(
          stopped.rows
          .filter(r => r.kind == Participant && r.title.contains("restored"))
          .length(),
          2,
        )
        let history = place.improve("history --lookup cancel")
        assert_true(history.rows[0].title.contains("confirmed"))
        place.offline_expiry(owner, plan)
        let fresh = place.improve(request)
        let retrial = fresh.preview.unwrap().to_string()
        assert_true(retrial != id)
        ignore(
          place.improve("approve-trial --request retry --preview " + retrial),
        )
        place.promote_improvement(owner, retrial)
        owner.policy = None
        let denied = place.run(
          "mission-control improve overview",
          folder="/code/checks",
        )
        assert_true(denied.exit != 0)
        assert_false(
          (denied.stdout + denied.stderr).contains("Repeated-checks"),
        )
      })
    },
  )
}
