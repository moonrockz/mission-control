///|
fn issue_record(
  p : IssuePlan,
  row : @app.IssuePlanRow,
  send : (IssueEvent) -> @cmd.Cmd,
  demo~ : Bool,
) -> Array[@html.Html] {
  let fields = [@html.h2(row.work.source.title())]
  if row.notice is Some(reason) {
    fields.push(@html.p(class="mc-issue-warning", reason))
  }
  let back = (label : String, page : IssuePage) => {
    issue_button(label, send(Page(page)))
  }
  let next = (label : String, event : IssueEvent) => {
    issue_button(label, send(event), primary=true)
  }
  let ai = (decision : @app.IssueDecision) => {
    issue_ai(decision, send(Assist(decision)))
  }
  let producer = issue_field("Producer", Producer, p.intent.producer, send)
  let file = @html.div([
    @html.h3("OpenSpec · " + row.slug.unwrap_or("")),
    @html.pre(row.proposal.unwrap_or("The proposal is unavailable.")),
  ])
  match p.page {
    Intake => ()
    Proposal =>
      if row.slug is Some(_) && !row.pending {
        fields.push(file)
        fields.push(
          @html.div(class="mc-issue-bar", [
            back("Issue", Intake),
            next(
              if row.product is Some(_) {
                "Open in Knowledge"
              } else {
                "Import to Knowledge"
              },
              Page(IntentDraft),
            ),
          ]),
        )
      } else {
        if row.pending {
          fields.push(
            @html.p(
              "Retry the same draft to finish creating the reserved proposal. Keep the original name and text.",
            ),
          )
        } else {
          fields.push(
            issue_group(
              [
                ("New change", !p.existing, send(Existing(false))),
                ("Link existing", p.existing, send(Existing(true))),
              ],
              "OpenSpec change",
            ),
          )
        }
        if p.existing {
          if p.candidates.is_empty() {
            fields.push(
              @html.p(
                "No available proposal in this workspace. Create a new change or refresh.",
              ),
            )
            return fields
          }
          fields.push(
            issue_picker(
              "Available change",
              Candidate,
              p.candidates,
              p.candidate,
              send,
            ),
          )
          fields.push(
            @html.p(
              "Compare the proposal before linking. All existing files stay intact.",
            ),
          )
          fields.push(ai(Related))
        } else {
          if row.pending {
            fields.push(@html.code(p.proposal.slug))
          } else {
            fields.push(ai(Draft))
            fields.push(issue_field("Change name", Slug, p.proposal.slug, send))
          }
          fields.push(issue_field("Why", Why, p.proposal.why, send, lines=2))
          fields.push(
            issue_field(
              "What changes",
              Changes,
              p.proposal.changes,
              send,
              lines=3,
            ),
          )
          fields.push(
            issue_field(
              "Acceptance examples",
              Examples,
              p.proposal.examples,
              send,
              lines=2,
            ),
          )
          fields.push(
            issue_field(
              "Open questions",
              Questions,
              p.proposal.questions,
              send,
              lines=2,
            ),
          )
          fields.push(
            @html.p("Creates proposal.md only. No handoff or run starts."),
          )
        }
        fields.push(
          @html.div(class="mc-issue-bar", [
            back("Issue", Intake),
            next(
              if row.pending {
                "Preview retry"
              } else if p.existing {
                "Compare existing change"
              } else {
                "Preview proposal"
              },
              Preview,
            ),
          ]),
        )
      }
    IntentDraft | Compare => {
      let comparing = p.page is Compare
      let creating = row.product is None
      if !creating {
        fields.push(
          @html.div(class="mc-issue-bar", [
            @html.code(row.work.promotion.map(p => p.path).unwrap_or("")),
            @html.strong(revision_label(row)),
          ]),
        )
      }
      if creating || comparing {
        if creating {
          if p.bundles.is_empty() {
            fields.push(
              @html.p(
                class="mc-issue-warning",
                "No writable product bundle. Check workspace access and refresh.",
              ),
            )
          } else {
            fields.push(
              issue_picker(
                "Product knowledge bundle",
                Bundle,
                p.bundles,
                p.intent.bundle,
                send,
              ),
            )
          }
        }
        let edit = @html.div([
          @html.h3(
            if comparing {
              "Proposed Knowledge draft"
            } else {
              "Draft preview"
            },
          ),
          issue_field("Purpose", Purpose, p.intent.purpose, send, lines=3),
          issue_field("Scope", Scope, p.intent.scope, send, lines=4),
          producer,
        ])
        if comparing {
          fields.push(
            @html.div(class="mc-issue-split", [
              @html.div([
                @html.h3("Knowledge · " + revision_label(row)),
                @html.p(row.purpose),
                @html.p(row.scope),
              ]),
              file,
            ]),
          )
          fields.push(
            @html.p(
              class="mc-issue-warning",
              "Review exclusions before expanding scope. A changed draft needs fresh approval.",
            ),
          )
          fields.push(edit)
        } else {
          fields.push(@html.div(class="mc-issue-split", [file, edit]))
          fields.push(
            @html.p(
              "Create one Draft with its public source and link the same proposal. GitHub and the proposal stay unchanged.",
            ),
          )
        }
        fields.push(ai(if comparing { ExplainChanges } else { Scope }))
        fields.push(
          @html.div(class="mc-issue-bar", [
            if comparing {
              back("Keep pending", IntentDraft)
            } else {
              back("OpenSpec", Proposal)
            },
            if comparing || !p.bundles.is_empty() {
              next(
                if comparing {
                  "Preview update"
                } else {
                  "Preview import"
                },
                Preview,
              )
            } else {
              @html.nothing
            },
          ]),
        )
      } else {
        fields.push(@html.h3("Purpose"))
        fields.push(@html.p(row.purpose))
        fields.push(@html.h3("Scope"))
        fields.push(@html.p(row.scope))
        if row.drift {
          fields.push(
            @html.p(
              class="mc-issue-warning",
              "Proposal changed since import. The saved intent still describes the reviewed version.",
            ),
          )
          fields.push(next("Compare versions", Page(Compare)))
        } else if row.work.delivery is Some(_) {
          fields.push(next("Delivery evidence", Page(Evidence)))
        } else {
          fields.push(ai(Scope))
          fields.push(producer)
          if row.ready && row.handed_off {
            fields.push(@html.p("Handoff recorded."))
          } else if row.ready && !row.reviewed {
            fields.push(
              @html.p("The Ready revision has not been recorded for review."),
            )
            fields.push(
              issue_button("Review Ready revision", send(RecordReview)),
            )
          } else if row.ready {
            fields.push(
              issue_field("Review evidence", Evidence, p.evidence, send),
            )
            fields.push(
              issue_field(
                "Required checks (comma separated)",
                Checks,
                p.checks,
                send,
              ),
            )
            fields.push(next("Preview handoff", Handoff))
          } else {
            fields.push(
              @html.p(
                "Record this revision for review. After marking it Ready, review the new revision before handoff.",
              ),
            )
            fields.push(
              @html.div(class="mc-issue-actions", [
                if row.reviewed {
                  next("Preview Ready status", MarkReady)
                } else {
                  next("Preview handoff review", RecordReview)
                },
              ]),
            )
          }
        }
        fields.push(
          @html.div(class="mc-issue-actions", [
            back("Issue", Intake),
            back("OpenSpec", Proposal),
          ]),
        )
      }
    }
    Evidence => {
      fields.push(
        @html.div(class="mc-issue-bar", [
          @html.b(row.slug.unwrap_or("OpenSpec")),
          @html.span("\{row.tasks_done} of \{row.tasks_total} tasks"),
        ]),
      )
      fields.push(
        @html.p(
          "Pull request · " + row.pull_request.unwrap_or("None recorded"),
        ),
      )
      if row.work.delivery is Some(delivery) {
        fields.push(
          @html.p(
            "Handoff · revision \{delivery.revision} · \{delivery.stream}",
          ),
        )
        fields.push(
          @html.p("Merge · " + delivery.merge.unwrap_or("No merge recorded")),
        )
        fields.push(@html.h3("Verification · " + delivery.verification))
        for check in delivery.checks {
          fields.push(
            @html.div(class="mc-issue-bar", [
              @html.strong(check.name),
              @html.span(
                (if check.result == "fresh" { "Passed" } else { check.result }) +
                " · " +
                check.revision.unwrap_or("No revision"),
              ),
              if check.evidence is Some(evidence) {
                @html.code(evidence)
              } else {
                @html.nothing
              },
            ]),
          )
        }
        if delivery.merge is Some(_) && delivery.verification != "verified" {
          fields.push(
            @html.p(
              class="mc-issue-warning",
              "Verification needs a passing result for every required check on the merged revision.",
            ),
          )
        }
        if !demo {
          fields.push(ai(ExplainChecks))
        }
      }
      if row.work.source is Issue(issue) {
        fields.push(
          @html.p(
            (if demo { "Sample issue" } else { "GitHub" }) +
            " · \{issue.state} · \{observation(row.work.observed_at)}",
          ),
        )
      }
      fields.push(
        @html.div(class="mc-issue-actions", [
          back("Issue", Intake),
          back("OpenSpec", Proposal),
          back("Handoff", IntentDraft),
        ]),
      )
    }
  }
  fields
}
