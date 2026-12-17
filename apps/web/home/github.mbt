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
        @html.small("Use a one-time user code."),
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
    Password | Busy(Token | PrepareReads({ credential: Pat, .. })) =>
      [
        @html.p(
          id="mc-github-token-help",
          if d.reading is Some(reading) {
            "Use a fresh token for @" +
            reading.user.login +
            ". It will not be saved. Review the selected reads before continuing."
          } else {
            "Use your own token. Mission Control asks GitHub for your login and ID. Review them before linking. Saving the token is optional."
          },
        ),
        @html.label([
          @html.text("GitHub personal access token"),
          @html.input(
            id="mc-github-token",
            input_type=Password,
            maxlength=2560,
            required=true,
            attrs=@html.Attrs::build()
              .disabled(d.github is Busy(Token | PrepareReads(_)))
              .attribute("aria-describedby", "mc-github-token-help")
              .attribute("autocomplete", "off")
              .attribute("spellcheck", "false"),
          ),
        ]),
        if d.github is Busy(Token | PrepareReads(_)) {
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            "Verifying your GitHub login and ID…",
          )
        } else {
          @html.nothing
        },
      ]
    ReadForm => {
      guard d.reading is Some(reading) else { return [] }
      fields.push(
        setup_line(
          Link,
          "Linked GitHub identity",
          "@" + reading.user.login + " · ID " + reading.user.id,
        ),
      )
      let names = r.github_repositories()
      if !names.is_empty() {
        fields.push(
          setup_choice(
            "Known repositories",
            ["", ..names.map(n => n.to_string())],
            reading.repository,
            n => if n == "" { "Enter owner/name" } else { n },
            n => send(RepositoryRead(Name(n))),
          ),
        )
      }
      fields.push(
        @html.label([
          @html.text("GitHub repository (owner/name)"),
          @html.input(
            value=reading.repository,
            maxlength=200,
            required=true,
            on_input=@cmd.Emit(name => send(RepositoryRead(Name(name)))),
          ),
        ]),
      )
      fields.push(@html.b(id="mc-read-lists", "Choose at least one list"))
      let choices : Array[@html.Html] = []
      for list in @app.GitHubList::all() {
        choices.push(
          @html.label(class="mc-read-choice", [
            @html.input(
              input_type=Checkbox,
              checked=reading.lists.contains(list),
              on_change=_ => send(RepositoryRead(Toggle(list))),
            ),
            @html.text(list.label()),
          ]),
        )
      }
      fields.push(
        @html.div(
          class="flow",
          attrs=@html.Attrs::build()
            .role("group")
            .attribute("aria-labelledby", "mc-read-lists"),
          choices,
        ),
      )
      fields.push(
        setup_choice(
          "Verify with",
          [@app.GitHubReadMethod::Pat, Device, Saved],
          reading.credential,
          c => c.label(),
          c => send(RepositoryRead(Credential(c))),
        ),
      )
      fields.push(
        @html.small(
          "Use a fresh token, approve on GitHub or reuse a credential you saved for this login.",
        ),
      )
      fields
    }
    ReviewReads(user, plan) =>
      [
        setup_line(
          Check,
          "Verified GitHub identity",
          "@" + user.login + " · ID " + user.id,
        ),
        setup_line(Branch, "Repository", plan.repository.to_string()),
        setup_line(Link, "Credential", plan.credential.label()),
        @html.h3("Selected reads"),
        @html.p(plan.lists.iter().map(l => l.label()).to_array().join(", ")),
        @html.small("Each check requests at most one item ID and discards it."),
      ]
    ReadResult(report) => {
      fields.push(@html.h3("Repository access"))
      fields.push(
        @html.p(attrs=@html.Attrs::build().role("status"), report.heading()),
      )
      for list in @app.GitHubList::all() {
        fields.push(
          @html.div(class="flow", [
            @html.b(list.label()),
            @html.span(report.result(list).label()),
          ]),
        )
      }
      fields
    }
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
            .attribute("aria-describedby", "mc-github-history mc-github-return")
            .attribute(
              "aria-labelledby", "mc-github-instructions mc-github-code",
            ),
          [
            @html.p(id="mc-github-instructions", [
              @html.text("Open "),
              @html.a(
                class="link",
                attrs=@html.Attrs::build().tabindex(0),
                href="https://github.com/login/device",
                target=Blank,
                rel="noopener noreferrer",
                escape=true,
                "github.com/login/device",
              ),
              @html.text(
                " in your browser. Check your login and approve only the request you started for Moonrockz Mission Control.",
              ),
            ]),
            @html.div(class="sample", [
              @html.h3(id="mc-github-code", code.display()),
              @html.p(
                "Waiting for approval · expires in \{(ms+999)/1000} seconds",
              ),
              @html.small(
                id="mc-github-history",
                "Clipboard history may keep a copy of this code.",
              ),
              @html.div(class="flow", [
                @rui.button(
                  type_="button",
                  class="primary",
                  on_click=send(CopyUserCode(CopyAndOpen)),
                  "Copy code and open GitHub",
                ),
                setup_button("Copy code", send(CopyUserCode(CopyOnly))),
              ]),
              @html.p(
                id="mc-github-copy-status",
                attrs=@html.Attrs::build().role("status"),
                "",
              ),
            ]),
            @html.p(
              id="mc-github-return",
              if d.reading is Some(_) {
                "Return here to review the repository and lists before checking access."
              } else {
                "Return here to review your GitHub login and ID. Nothing is linked until you confirm in Mission Control."
              },
            ),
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
      fields.push(
        @html.p(
          "Wrong GitHub account? Cancel and verify again with the correct account. For device approval, switch accounts on GitHub first.",
        ),
      )
      let data = { ..r.data, records: v.records, }
      match d.phase {
        Find => {
          fields.push(
            setup_option(
              Link,
              "Link without a directory record",
              "Choose your Individual later in Account",
              send(Phase(Alone)),
            ),
          )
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
        Alone => fields.push(@html.p("This link belongs only to your Account."))
        _ => fields.push(relationships(data, d.person()))
      }
      if d.phase is (Inspect | Create | Alone) {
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
        if v.account.bind(a => a.person) is None {
          fields.push(
            setup_button(
              if d.phase is Alone {
                "Choose an Individual"
              } else {
                "Choose another Individual"
              },
              send(Phase(Find)),
            ),
          )
        }
      }
      fields
    }
    ReviewLink(review) => {
      fields.push(setup_line(Layers, "Instance", instance.to_string()))
      fields.push(
        setup_line(
          Link,
          "GitHub",
          "@" + review.identity.login + " · ID " + review.identity.id,
        ),
      )
      if review.person is Some(person) {
        fields.push(setup_line(Layers, "Individual", person.label()))
      }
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
