///|
fn github_methods(
  model : Model,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  [
    @html.div(class="sample", [
      @html.div(class="flow", [
        @rui.button(
          type_="button",
          class="primary",
          disabled=model.setup.pending,
          on_click=send(GitHub(Device)),
          "Approve on GitHub",
        ),
        @html.small("Use a one-time device code."),
      ]),
      @html.div(class="flow", [
        @rui.button(
          type_="button",
          disabled=model.setup.pending,
          on_click=send(ShowToken),
          "Enter a personal access token",
        ),
        @html.small(
          "Verify your GitHub login and ID. No repository access needed.",
        ),
      ]),
      @html.div(class="flow", [
        setup_button("Use active GitHub CLI login", send(GitHub(Cli))),
        setup_button("Saved credentials", send(GitHub(Storage))),
      ]),
    ]),
    if model.setup.account_view {
      setup_button("Continue locally", send(Close))
    } else if model.setup.report.bind(r => r.data.account) is None {
      setup_button(
        "Continue locally",
        send(Save(Skip({ project: None, step: "profile", }), Some(Role))),
      )
    } else {
      @html.nothing
    },
  ]
}

///|
fn github_fields(
  instance : @app.InstanceName,
  d : @state.SetupDraft,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let fields : Array[@html.Html] = []
  match d.github {
    // Keep the field mounted until the private connection consumes and clears it.
    Password | Busy(Token) =>
      [
        @html.p(
          id="mc-github-token-help",
          "Use your own token. Mission Control asks GitHub for your login and ID. Review them before linking. Saving the token is optional.",
        ),
        @html.label([
          @html.text("GitHub personal access token"),
          @html.input(
            id="mc-github-token",
            input_type=Password,
            maxlength=2560,
            required=true,
            attrs=@html.Attrs::build()
              .disabled(d.github is Busy(Token))
              .attribute("aria-describedby", "mc-github-token-help")
              .attribute("autocomplete", "off")
              .attribute("spellcheck", "false"),
          ),
        ]),
        if d.github is Busy(Token) {
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            "Verifying your GitHub login and ID…",
          )
        } else {
          @html.nothing
        },
      ]
    Busy(_) =>
      [
        @html.p(
          attrs=@html.Attrs::build().role("status"),
          "Waiting for Mission Control…",
        ),
      ]
    Approval(code, ms) =>
      [
        @html.div(
          id="mc-github-approval",
          attrs=@html.Attrs::build()
            .tabindex(-1)
            .role("group")
            .attribute(
              "aria-labelledby", "mc-github-instructions mc-github-code",
            ),
          [
            @html.p(
              id="mc-github-instructions",
              "Open https://github.com/login/device and enter this code. Only approve a request you started.",
            ),
            @html.div(class="sample", [
              @html.h3(id="mc-github-code", code.display()),
              @html.p(
                "Waiting for approval · expires in \{(ms+999)/1000} seconds",
              ),
            ]),
          ],
        ),
      ]
    Selection(v) => {
      fields.push(
        setup_line(
          Check,
          "Verified GitHub identity",
          "@" + v.identity.login + " · ID " + v.identity.id,
        ),
      )
      fields.push(@html.p("Wrong GitHub account? Cancel and verify again."))
      let data = { ..r.data, records: v.records, }
      match d.phase {
        Find => {
          fields.push(
            setup_option(
              Plus,
              "Create my directory record",
              "Add a new Individual",
              send(New(Individual)),
            ),
          )
          fields.append(directory_list(d, data, true, send))
        }
        Create => fields.append(person_fields(d, send))
        _ => fields.push(relationships(data, d.person()))
      }
      if d.phase is (Inspect | Create) {
        if v.can_remember {
          fields.push(
            setup_choice(
              "Credential",
              [false, true],
              d.remember,
              v => {
                if v {
                  "Save in this computer’s secure store"
                } else {
                  "Use once"
                }
              },
              value => send(Remember(value)),
            ),
          )
        } else {
          fields.push(
            @html.p(
              "Secure saving is unavailable for this method or store. Verification is temporary.",
            ),
          )
        }
        if v.account is None {
          fields.push(
            setup_button("Choose another Individual", send(Phase(Find))),
          )
        }
      }
      fields
    }
    ReviewLink(review) => {
      let link = review.link
      fields.push(setup_line(Layers, "Instance", instance.to_string()))
      fields.push(
        setup_line(
          Link,
          "GitHub",
          "@" + link.identity.login + " · ID " + link.identity.id,
        ),
      )
      fields.push(setup_line(Layers, "Individual", link.person.label()))
      for edge in review.relationships {
        fields.push(@html.p(edge.summary()))
      }
      fields.push(@html.p(review.effect()))
      fields
    }
    Storage(state) => {
      fields.push(@html.h3("Saved credentials"))
      fields.push(
        @html.p(
          if state.available {
            "Secure store available."
          } else {
            "Secure store unavailable. You can still verify temporarily."
          },
        ),
      )
      if r.data.account is Some(a) {
        for id in a.identities {
          fields.push(setup_line(Link, "@" + id.login, state.label(id.id)))
          if state.saved.contains(id.id) {
            fields.push(
              setup_button("Reuse for @" + id.login, send(GitHub(Reuse(id.id)))),
            )
          }
        }
      }
      if state.cleanup {
        fields.push(@html.p("Cleanup pending. Unlock the store and try again."))
        fields.push(setup_button("Retry removal", send(GitHub(Cleanup))))
      }
      fields
    }
    Methods | Result(_) | Retry => fields
  }
}
