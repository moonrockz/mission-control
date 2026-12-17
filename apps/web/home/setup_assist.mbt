///|
using @state {type SetupAssistEvent, type SetupReview}

///|
fn assist_header(icon : @assets.Icon, items : Array[@html.Html]) -> @html.Html {
  @html.div(
    class="assist-summary",
    [@html.span(class="assist-mark", @assets.decorative_icon(icon)), ..items],
  )
}

///|
fn assist_sources(
  review : SetupReview,
  disclosure : @app.SetupDisclosure,
  send : (SetupAssistEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let offer = review.offer
  let input = review.input
  let fields = [assist_header(Bot, [@html.h2("What can the agent use?")])]
  fields.push(@html.small("Provider host · " + offer.host))
  if offer.report.workspace is None {
    fields.push(
      @html.p("Choose a repository in setup for product and file suggestions."),
    )
  } else if offer.report.notice is Some(notice) {
    fields.push(@html.p(notice))
  }
  let selected : Map[String, Bool] = Map([])
  for id in input.sources {
    selected[id] = true
  }
  for source in disclosure.sources {
    fields.push(
      @html.div(class="assist-source", [
        @html.label([
          @html.input(
            input_type=Checkbox,
            attrs=@html.Attrs::build().aria_label(
              if source.id.has_prefix("product-") {
                source.label + " · " + source.detail
              } else {
                source.label
              },
            ),
            checked=selected.contains(source.id),
            on_change=_ => send(Source(source.id)),
          ),
          @html.text(source.label),
        ]),
        @html.p(source.detail),
      ]),
    )
  }
  if offer.usage is None || offer.notice is Some(_) {
    fields.push(setup_button("Open Claude Code settings", send(Preferences)))
  } else if offer.providers.is_empty() && !offer.guided {
    if offer.notice is None {
      fields.push(
        @html.p("No read-only provider is available. Continue manually."),
      )
    }
  } else {
    fields.push(
      @html.div(class="assist-fields", [
        if offer.guided {
          @html.b("Claude Code · External session")
        } else {
          @html.label([
            @html.text("Read-only provider"),
            @html.select(
              on_change=id => send(Provider(id)),
              offer.providers
              .iter()
              .map(id => {
                @html.option(
                  value=id,
                  selected=id == input.provider,
                  @app.setup_provider_label(id),
                )
              })
              .to_array(),
            ),
          ])
        },
        if offer.can_create() {
          setup_field(
            "Product name (optional)",
            input.title,
            v => send(Title(v)),
            optional=true,
          )
        } else {
          @html.nothing
        },
      ]),
    )
    fields.push(
      @html.label([
        @html.text("How do you work? (optional)"),
        @html.input(
          value=input.work,
          maxlength=500,
          placeholder="I design systems and review technical decisions.",
          auto_complete="off",
          on_input=v => send(Work(v)),
        ),
      ]),
    )
    fields.push(
      @html.p(
        class="assist-note",
        claude_disclosure(offer.usage, offer.guided) +
        " Only share facts and work details that are safe to send.",
      ),
    )
    let facts = disclosure.candidates
    if !facts.is_empty() {
      fields.push(
        @html.details([
          @html.summary(class="assist-via", "What will be sent"),
          @html.div(
            class="assist-quote",
            [
              ..facts.map(f => @html.p(f.fact)),
              if !input.work.is_empty() {
                @html.p(input.work)
              } else {
                @html.nothing
              },
            ],
          ),
        ]),
      )
    }
    if disclosure.problem is Some(message) {
      fields.push(
        @html.p(attrs=@html.Attrs::build().aria_live("polite"), message),
      )
    }
  }
  fields
}

///|
fn assist_tabs(
  label : String,
  choices : Array[(String, Bool, @cmd.Cmd)],
) -> @html.Html {
  @html.div(
    class="assist-tabs",
    attrs=@html.Attrs::build().role("group").aria_label(label),
    choices.map(entry => {
      let (title, active, cmd) = entry
      @html.button(
        type_="button",
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=cmd,
        [
          if active {
            @assets.decorative_icon(Check, size=Sm)
          } else {
            @html.nothing
          },
          @html.text(title),
        ],
      )
    }),
  )
}

///|
fn assist_citation(label : String, detail : String) -> @html.Html {
  @html.details([
    @html.summary(class="assist-via", [
      @assets.decorative_icon(FileText, size=Sm),
      @html.text(label),
    ]),
    @html.div(class="assist-quote", detail),
  ])
}

///|
fn advice_row(
  review : SetupReview,
  i : Int32,
  row : @app.SetupAdvice,
  send : (SetupAssistEvent) -> @cmd.Cmd,
) -> @html.Html {
  let report = review.offer.report
  let edit = choice => send(Change(i, choice))
  let title = match row.choice {
    Owner(_, _) =>
      report.overviews
      .iter()
      .find_first(o => o.source.bundle + o.source.document == row.evidence)
      .bind(o => o.owner)
      .map(name => "What does “" + name + "” refer to?")
      .unwrap_or(row.title())
    _ => row.title()
  }
  let id = "mc-advice-" + i.to_string()
  let suffix = if report.catalog.length() > 1 {
    " · " + row.evidence
  } else {
    ""
  }
  let label = match row.choice {
    Link(p, _) => "Include " + p.name + " product link" + suffix
    Teams(team) => "Review " + team.label() + " in My teams"
    VerifiedProfile(identity) => "Review @" + identity.login + " in My profile"
    _ => title
  }
  let body = [
    @html.div(class="assist-line", [
      if row.choice is Owner(_, _) {
        @html.h2(title)
      } else {
        @html.label(
          attrs=@html.Attrs::build().attribute("for", id),
          @html.b(title),
        )
      },
      @html.button(
        type_="button",
        class="assist-dismiss",
        title="Dismiss suggestion",
        attrs=@html.Attrs::build().aria_label("Dismiss " + title + suffix),
        on_click=send(Dismiss(i)),
        @assets.decorative_icon(Close, size=Sm),
      ),
    ]),
  ]
  match row.choice {
    Link(p, _) => {
      body.push(
        @html.div(class="assist-product", [
          @assets.decorative_icon(Package, size=Sm),
          @html.b(p.name),
          @html.small("Product catalog"),
        ]),
      )
      if report.overview(p) is Some(info) && !info.description.is_empty() {
        body.push(@html.p(info.description))
      }
      body.push(
        assist_citation(
          row.evidence,
          row.detail + " Linking reuses the Studio document.",
        ),
      )
    }
    Owner(kind, name) => {
      body.push(
        @html.p(
          "The product lists this owner without specifying a team or an organization.",
        ),
      )
      body.push(
        assist_tabs("Owner", [
          ("Team", kind == Some(Team), edit(Owner(Some(Team), name))),
          (
            "Organization",
            kind == Some(Organization),
            edit(Owner(Some(Organization), name)),
          ),
          ("Decide later", kind is None, edit(Owner(None, name))),
        ]),
      )
      if kind is Some(group) {
        body.push(
          @html.div(class="assist-fields", [
            setup_field(group.label() + " name", name, v => edit(Owner(kind, v))),
          ]),
        )
        let matches = row.matching_parties(report)
        body.push(
          @html.p(
            if matches.is_empty() {
              "Check People & teams before creating a record."
            } else {
              "Found in People & teams · " +
              matches.map(p => p.label()).join(", ")
            },
          ),
        )
      }
      body.push(assist_citation("Owner in " + row.evidence, row.detail))
    }
    DraftProduct(name, component) => {
      if row.selected {
        body.push(
          @html.div(class="assist-fields", [
            setup_field("Product name", name, v => {
              edit(DraftProduct(v, component))
            }),
          ]),
        )
      } else {
        body.push(@html.p(name))
      }
      body.push(assist_citation(row.evidence, row.detail))
    }
    _ => {
      body.push(@html.p(row.preview(report)))
      body.push(assist_citation(row.evidence, row.detail))
    }
  }
  if row.selected {
    match row.choice {
      Link(_, component) | DraftProduct(_, component) => {
        let scope = fn(value : String?) {
          match row.choice {
            Link(p, _) => edit(Link(p, value))
            DraftProduct(name, _) => edit(DraftProduct(name, value))
            _ => @cmd.none
          }
        }
        body.push(
          assist_tabs("Scope", [
            ("Whole product", component is None, scope(None)),
            (
              "Component",
              component is Some(_),
              scope(Some(component.unwrap_or(row.previous_component))),
            ),
          ]),
        )
        if component is Some(value) {
          body.push(
            @html.div(class="assist-fields", [
              setup_field("Component name", value, v => scope(Some(v))),
            ]),
          )
        }
      }
      DefaultPersona(key) => {
        let roles = @app.setup_personas()
        body.push(
          @html.div(class="assist-fields", [
            setup_choice(
              "Persona",
              roles.map(p => p.0),
              key,
              k => {
                roles
                .iter()
                .find_first(p => p.0 == k)
                .map(p => p.1)
                .unwrap_or(k)
              },
              k => edit(DefaultPersona(k)),
            ),
          ]),
        )
      }
      Repository(path) =>
        body.push(
          setup_field("Local folder", path, v => edit(Repository(v)), path=true),
        )
      Factory(agent) =>
        body.push(
          @html.div(class="assist-fields", [
            setup_choice(
              "Agent",
              @app.FactoryAgentId::all().iter().to_array(),
              agent,
              a => a.label(),
              a => edit(Factory(a)),
            ),
          ]),
        )
      _ => ()
    }
  }
  @html.div(class="assist-row", [
    if row.choice is Owner(_, _) {
      @assets.decorative_icon(Users, size=Sm)
    } else {
      @html.input(
        input_type=Checkbox,
        id~,
        checked=row.selected,
        attrs=@html.Attrs::build().aria_label(label),
        on_change=_ => send(Include(i)),
      )
    },
    @html.div(body),
  ])
}

///|
fn assist_result(
  icon : @assets.Icon,
  title : String,
  detail : String,
  action~ : @html.Html = @html.nothing,
) -> @html.Html {
  @html.div(class="assist-result", [
    @assets.decorative_icon(icon, size=Sm),
    @html.div([@html.b(title), @html.p(detail), action]),
  ])
}

///|
fn assist_results(
  review : SetupReview,
  applied : Bool,
  send : (SetupAssistEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let report = review.offer.report
  let rows = [
    assist_header(if applied { Check } else { Repo }, [
      @html.b(report.project.map(p => p.name).unwrap_or("Home setup")),
    ]),
  ]
  for row in review.rows {
    guard row.selected else { continue }
    let step = @state.advice_step(row)
    let title = step_info(step).0
    let icon : @assets.Icon = match step {
      Catalog => Package
      People | Teams | Profile => Users
      Role => Target
      Factory => Wrench
      _ => Repo
    }
    rows.push(
      assist_result(
        icon,
        title,
        row.preview(report),
        action=if applied {
          setup_button("Review " + title, send(Editor(step)))
        } else {
          @html.nothing
        },
      ),
    )
  }
  if review.rows.iter().any(r => r.choice is Owner(None, _)) &&
    !review.rows.iter().any(r => r.selected && r.choice is Owner(_, _)) {
    rows.push(
      assist_result(
        Users,
        "People & teams",
        "Owner type left open. You can return to this later.",
      ),
    )
  }
  rows.push(
    assist_result(
      Shield,
      "Unchanged",
      "Account, team memberships and saved preferences",
    ),
  )
  rows
}

///|
fn setup_assist_view(
  s : @state.Setup,
  send : (SetupAssistEvent) -> @cmd.Cmd,
) -> @html.Html {
  let manual = setup_button("Continue manually", send(Continue))
  let cancel = setup_button("Cancel", send(Back))
  let primary = fn(label : String, event : SetupAssistEvent, disabled : Bool) {
    @html.button(
      type_="button",
      class="primary",
      disabled~,
      on_click=send(event),
      [
        @html.text(label),
        @assets.decorative_icon(
          if event is Apply {
            Check
          } else {
            ChevronRight
          },
          size=Sm,
        ),
      ],
    )
  }
  let (title, fields, left, right) = match s.panel {
    Inspecting(_)
    | Asking(_)
    | Checking(_)
    | Preparing(_)
    | Returning(_, _, _) => {
      let status = match s.panel {
        Inspecting(_) => "Checking available sources and providers…"
        Asking(_) => "Asking the read-only provider…"
        _ => "Checking for changes…"
      }
      (
        "Assist setup",
        [@html.p(attrs=@html.Attrs::build().role("status"), status)],
        cancel,
        @html.nothing,
      )
    }
    Unavailable(_) =>
      (
        "Assist setup",
        [setup_button("Open Claude Code settings", send(Preferences))],
        manual,
        primary("Check again", Open, false),
      )
    External(_, packet, response) =>
      (
        "Claude Code · External session",
        [
          handoff_fields(packet, response, text => send(Response(text))),
          setup_button("Change sources", send(Back)),
        ],
        manual,
        primary("Validate response", ReadReturn, response.trim().is_empty()),
      )
    Sources(review) => {
      let external = review.offer.guided
      let disclosure = if external {
        review.input.manual_disclosure(review.offer)
      } else {
        review.input.disclosure(review.offer)
      }
      (
        "Assist setup",
        assist_sources(review, disclosure, send),
        if review.rows.is_empty() {
          manual
        } else {
          @html.div(class="flow", [
            manual,
            setup_button("Back to suggestions", send(Back)),
          ])
        },
        primary(
          if external {
            "Prepare handoff"
          } else if review.sent {
            "Review sources again"
          } else {
            "Suggest answers"
          },
          Ask,
          !review.sent &&
          (
            review.offer.usage is None ||
            review.offer.notice is Some(_) ||
            disclosure.problem is Some(_)
          ),
        ),
      )
    }
    Suggestions(review) => {
      let count = review.input.sources.length()
      let box = [
        assist_header(Bot, [
          @html.b(@app.setup_provider_label(review.input.provider)),
          @html.small(
            if review.offer.guided {
              "· External session"
            } else {
              "· Read-only"
            },
          ),
          @html.button(
            type_="button",
            class="push",
            on_click=send(ShowSources),
            [
              @html.text("Sources (" + count.to_string() + ")"),
              @assets.decorative_icon(ChevronRight, size=Sm),
            ],
          ),
        ]),
      ]
      for i, row in review.rows {
        box.push(advice_row(review, i, row, send))
      }
      let problem = @app.review_setup_advice(review.offer.report, review.rows)
      if review.rows.is_empty() {
        box.push(
          @html.p(
            "No suggestions for the remaining answers. Change sources or continue manually.",
          ),
        )
      } else if problem is Err(message) &&
        review.rows.iter().any(r => r.selected) {
        box.push(
          @html.p(attrs=@html.Attrs::build().aria_live("polite"), message),
        )
      }
      (
        "Review setup suggestions",
        box,
        manual,
        primary("Review draft", ReviewDraft, problem is Err(_)),
      )
    }
    Preview(review) =>
      (
        "Review draft",
        assist_results(review, false, send),
        setup_button("Back", send(Back)),
        primary("Apply to draft", Apply, false),
      )
    Applied(review) =>
      (
        "Your setup draft",
        assist_results(review, true, send),
        @html.small("Draft only · Nothing saved"),
        primary("Continue setup", Continue, false),
      )
    Closed | Manual(_) => return @html.nothing
  }
  if s.problem is Some(message) {
    fields.push(@html.p(attrs=@html.Attrs::build().role("alert"), message))
  }
  match s.panel {
    Suggestions(review) | Sources(review) if review.offer.notice is Some(text) =>
      fields.push(@html.p(attrs=@html.Attrs::build().role("status"), text))
    _ => ()
  }
  @html.div(class="mc-today mc-setup-scroll", [
    @html.div(class="mc-setup mc-setup-assist", [
      @html.div(class="assist-crumb", [
        @assets.decorative_icon(House, size=Sm),
        @html.text("Home"),
        @assets.decorative_icon(ChevronRight, size=Sm),
        @html.b("Setup"),
        if s.report.bind(r => r.project) is Some(p) {
          @html.small(class="push", [
            @assets.decorative_icon(Repo, size=Sm),
            @html.text(p.name),
          ])
        } else {
          @html.nothing
        },
      ]),
      @html.div(class="assist-title", [
        @html.h1(
          id="mc-setup-heading",
          attrs=@html.Attrs::build().tabindex(-1),
          title,
        ),
        if s.panel is Applied(_) {
          @html.button(type_="button", on_click=send(Back), [
            @assets.decorative_icon(Pencil, size=Sm),
            @html.text("Edit"),
          ])
        } else {
          @html.nothing
        },
      ]),
      @html.section(class="assist-box", fields),
      @html.div(class="assist-actions", [left, right]),
    ]),
  ])
}
