///|
fn handoff_fields(
  packet : String,
  response : String,
  change : (String) -> @cmd.Cmd,
) -> @html.Html {
  @html.div(class="mc-issue-handoff", [
    @html.h2("Review the handoff"),
    @html.p(
      "Review this exact request before using it in the same Claude Code environment. Mission Control cannot verify external permissions or billing. Never paste tokens or login output.",
    ),
    @html.label(class="mc-issue-field", [
      @html.text("Request for Claude Code"),
      @html.textarea(read_only=true, value=packet, rows=8, @html.nothing),
    ]),
    @html.label(class="mc-issue-field", [
      @html.text("Returned JSON"),
      @html.textarea(
        value=response,
        rows=5,
        // Let the validator reject an oversized return. Browser truncation
        // could otherwise turn an invalid paste into a valid JSON prefix.
        on_input=v => change(v),
        @html.nothing,
      ),
    ]),
    @html.p(
      "Validation checks the request, sources and draft before showing suggestions. Nothing is saved.",
    ),
  ])
}

///|
fn issue_assist_fields(
  p : IssuePlan,
  send : (IssueEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let fields = [@html.h2(p.row.map(r => r.work.source.title()).unwrap_or(""))]
  let back = issue_button("Change sources", send(Back))
  match p.assist {
    Closed => ()
    Choosing(choice) => {
      if choice.decision is Related {
        fields.push(
          issue_picker(
            "Local OpenSpec candidate",
            Candidate,
            p.candidates,
            p.candidate,
            send,
          ),
        )
      } else if choice.decision is (Draft | Scope) {
        fields.push(
          issue_field(
            if choice.decision is Scope {
              "Temporary Knowledge excerpt (optional)"
            } else {
              "Temporary issue excerpt (optional)"
            },
            Excerpt,
            choice.excerpt,
            send,
            lines=3,
          ),
        )
        fields.push(
          @html.label(class="mc-issue-check", [
            @html.input(input_type=Checkbox, checked=choice.include_text, on_change=_ => {
              send(ChooseExcerpt)
            }),
            @html.text("Include this excerpt"),
          ]),
        )
        fields.push(
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            if choice.include_text {
              "The selected excerpt will be included in the review."
            } else if choice.decision is Scope {
              "Review the proposal and linked intent without the excerpt."
            } else {
              "Only the issue title will be used. No comments or files."
            },
          ),
        )
      }
      fields.push(
        @html.p("Review the local selection before sending anything."),
      )
      fields.push(
        issue_button("Review sources", send(ShowSources), primary=true),
      )
    }
    Consent(offer) => {
      let usage = offer.offer.usage
      fields.push(@html.small("Provider host · " + offer.offer.host))
      if usage is None || offer.offer.notice is Some(_) {
        fields.push(
          @html.p(
            class="mc-issue-warning",
            offer.offer.notice.unwrap_or("Claude Code has no saved connection."),
          ),
        )
        fields.push(
          issue_button("Open Claude Code settings", send(Preferences)),
        )
        return fields
      }
      fields.push(@html.h3("Selected sources"))
      for source in offer.sources {
        fields.push(
          @html.div(class="mc-issue-source", [
            @html.strong(source.reference),
            @html.p(source.text),
          ]),
        )
      }
      let api = !offer.offer.guided
      fields.push(@html.p(claude_disclosure(usage, offer.offer.guided)))
      fields.push(
        @html.div(class="mc-issue-bar", [
          back,
          issue_button(
            if api {
              "Get suggestions"
            } else {
              "Prepare handoff"
            },
            send(Ask),
            primary=true,
          ),
        ]),
      )
    }
    External(_, packet, response) => {
      fields.push(handoff_fields(packet, response, v => send(Returned(v))))
      fields.push(
        @html.div(class="mc-issue-bar", [
          back,
          issue_button("Validate response", send(ReadReturn), primary=true),
        ]),
      )
    }
    Suggestions(offer, rows, answer) => {
      fields.push(
        @html.div(class="mc-issue-bar", [
          @html.h3(
            if offer.choice.decision is Draft {
              "Proposal suggestions"
            } else {
              "Review suggestions"
            },
          ),
          back,
        ]),
      )
      for idx, row in rows {
        if row.field is Some(field) {
          let label = match field {
            Why => "Why"
            Changes => "What changes"
            Examples => "Acceptance examples"
            Questions => "Open questions"
            Purpose => "Purpose"
            _ => "Scope"
          }
          fields.push(
            @html.div(class="mc-issue-source", [
              @html.div(class="mc-issue-bar", [
                @html.label(class="mc-issue-check", [
                  @html.input(input_type=Checkbox, checked=row.picked, on_change=_ => {
                    send(Select(idx))
                  }),
                  @html.text(label),
                ]),
                @html.small(row.source),
              ]),
              @html.textarea(
                value=row.text,
                rows=3,
                attrs=@html.Attrs::build().aria_label(label),
                on_input=v => send(Revise(idx, v)),
                @html.nothing,
              ),
              if !row.original.is_empty() {
                @html.details([
                  @html.summary("Compare with your draft"),
                  @html.p(row.original),
                ])
              } else {
                @html.nothing
              },
            ]),
          )
        } else {
          fields.push(
            @html.div(class="mc-issue-note", [
              @html.p(row.text),
              @html.small(row.source),
            ]),
          )
        }
      }
      if rows.iter().any(row => row.field is (Some(Changes) | Some(Scope))) {
        fields.push(
          @html.div(class="mc-issue-warning", [
            issue_field("Scope answer (optional)", Answer, answer, send),
            issue_button("Add answer to suggested scope", send(AnswerScope)),
            @html.p(
              "Leave blank to defer. Review the revised text and select it to apply.",
            ),
          ]),
        )
      }
      fields.push(
        @html.details(
          open=!(offer.choice.decision is Draft),
          [
            @html.summary("Evidence"),
            ..offer.sources
            .iter()
            .map(s => {
              @html.div(class="mc-issue-source", [
                @html.b(s.reference),
                @html.p(s.text),
              ])
            })
            .to_array(),
          ],
        ),
      )
      if rows.iter().any(row => row.field is Some(_)) {
        fields.push(
          @html.div(class="mc-issue-bar", [
            issue_button("Discard suggestions", send(EndAssist)),
            issue_button("Apply to draft", send(Apply), primary=true),
          ]),
        )
      } else {
        fields.push(
          issue_button(
            if offer.choice.decision is Related {
              "Compare existing change"
            } else {
              "Return"
            },
            send(
              if offer.choice.decision is Related {
                Existing(true)
              } else {
                EndAssist
              },
            ),
            primary=true,
          ),
        )
      }
    }
  }
  fields
}

///|
fn claude_disclosure(usage : @app.ClaudeMethod?, guided : Bool) -> String {
  let route = if usage is Some(Subscription) {
    "Subscription · Run claude auth status --text in the same terminal and confirm your subscription login. Resolve conflicting API keys first. External permissions and billing are unverified."
  } else if guided {
    "Use your existing Claude Code connection in a separate session. External permissions and billing are unverified."
  } else if usage is Some(ExistingConnection) {
    "Your existing Claude Code connection receives the selected sources. Billing is unverified."
  } else {
    "API key · The configured connection receives the selected sources. API credits or charges may apply."
  }
  if usage is Some(ExistingConnection) {
    route +
    " Confirm the provider, region and model with your administrator in this same environment."
  } else {
    route
  }
}
