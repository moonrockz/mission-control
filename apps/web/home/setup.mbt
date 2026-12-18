///|
using @state {type SetupStep, type SetupDraft, type SetupEvent}

///|
fn step_info(
  step : SetupStep,
) -> (String, String, String, String, String, String) {
  match step {
    Profile =>
      (
        "My profile", "Link my identity", "Account", "My profile", "Connect your GitHub identity to your Account, or choose your own Individual.",
        "",
      )
    Teams =>
      (
        "My teams", "Choose memberships", "Account", "My teams", "Choose the teams to list on your Individual. Membership grants no permissions.",
        "Review my teams",
      )
    Role =>
      (
        "Default persona", "Home · Personalize Today", "Personal settings", "How do you usually work?",
        "Choose your default persona. You can switch in Account at any time. Your permissions stay the same.",
        "Save and continue",
      )
    Repository =>
      (
        "Repository", "Knowledge · Find docs", "On this computer", "Open a repository",
        "Choose a checkout to register as a workspace. We’ll look for existing setup before suggesting anything new.",
        "Check repository",
      )
    Factory =>
      (
        "Skills & factory", "Repo · Skills & tooling", "On this computer", "Add Mission Control skills and factory tooling",
        "Install the shared factory skills, selected agent wrappers, language profile, optional OpenSpec schema, and .gitattributes LF rules.",
        "Review files",
      )
    Catalog =>
      ("Product association", "Required", "", "Product association", "", "")
    People =>
      (
        "People & teams", "Home · Find owners", "People › Directory", "Connect people and teams",
        "Add a record on its own or choose how it relates to your work.", "Save record",
      )
    ReviewSetup =>
      (
        "Setup checklist", "Check required and optional steps", "Home", "Setup",
        "", "",
      )
  }
}

///|
fn setup_line(
  icon : @assets.Icon,
  title : String,
  detail : String,
) -> @html.Html {
  @html.div(class="flow", [
    @assets.decorative_icon(icon, size=Sm),
    @html.strong(title),
    @html.span(class="muted", detail),
  ])
}

///|
fn setup_review(
  r : @app.SetupReport,
  persona : @state.HomePersona?,
) -> @html.Html {
  let lines = [
    setup_line(
      Target,
      "Home",
      persona
      .map(p => "Today for " + p.label())
      .unwrap_or("Today with default ordering"),
    ),
  ]
  if r.project is Some(p) {
    lines.push(
      setup_line(
        Folder,
        p.name,
        "Browse the workspace in \{@state.StripItem::Knowledge.label()} and \{@state.StripItem::Intent.label()}",
      ),
    )
  }
  if r.repo_setup is Some(rs) {
    match rs.factory {
      Healthy(summary) =>
        lines.push(
          setup_line(
            Check,
            "Skills & factory",
            summary +
            (if !rs.agents.is_empty() {
              " · " + rs.agents.iter().map(a => a.id()).join(", ")
            } else {
              ""
            }),
          ),
        )
      Outdated(detail) =>
        lines.push(setup_line(Warning, "Skills & factory", detail))
      NeedsAttention(problems) =>
        lines.push(
          setup_line(Warning, "Skills & factory", problems.iter().join("; ")),
        )
      NotInstalled => ()
    }
  }
  if r.project is Some(_) {
    lines.push(
      setup_line(
        Link,
        "Product association",
        if r.project_complete() {
          "Complete"
        } else {
          "Product required"
        },
      ),
    )
  }
  for path in r.resolve_products(r.links().map(l => l.product)).paths {
    lines.push(
      setup_line(
        Branch,
        if path.problem is Some(_) {
          "Check link"
        } else {
          "Product path"
        },
        path.label(),
      ),
    )
  }
  for l in r.links() {
    lines.push(
      setup_line(
        Package,
        l.product.name,
        l.component
        .map(c => "Legacy Component label · " + c)
        .unwrap_or("Direct link"),
      ),
    )
  }
  for link in r.data.records {
    lines.push(setup_line(Layers, link.party.kind.label(), link.summary()))
  }
  @html.div(lines)
}

///|
fn setup_field(
  label : String,
  value : String,
  change : (String) -> @cmd.Cmd,
  optional~ : Bool = false,
  path~ : Bool = false,
) -> @html.Html {
  @html.label([
    @html.text(label),
    @html.input(
      value~,
      maxlength=if path { 4096 } else { 80 },
      required=!optional,
      on_input=@cmd.Emit(change),
    ),
  ])
}

///|
fn[T : Eq] setup_choice(
  label : String,
  values : Array[T],
  selected : T,
  show : (T) -> String,
  change : (T) -> @cmd.Cmd,
) -> @html.Html {
  let options : Array[@html.Html] = []
  for i, v in values {
    options.push(
      @html.option(value=i.to_string(), selected=v == selected, show(v)),
    )
  }
  @html.label([
    @html.text(label),
    @html.select(
      on_change=@cmd.Emit(key => {
        for i, v in values {
          if i.to_string() == key {
            return change(v)
          }
        }
        @cmd.none
      }),
      options,
    ),
  ])
}

///|
fn product_label(p : @app.SetupProduct) -> String {
  p.label()
}

///|
fn setup_form(
  model : Model,
  step : SetupStep,
  d : SetupDraft,
  r : @app.SetupReport,
  send : (SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let fields : Array[@html.Html] = []
  match step {
    Role => {
      let roles : Array[@state.HomePersona] = [
        Engineer,
        EngineeringLead,
        Architect,
        ProductOwner,
        EngineeringDirector,
        ProductDirector,
        TeamLead,
      ]
      fields.push(
        @html.div(
          class="mc-persona-options",
          attrs=@html.Attrs::build().role("group").aria_label("Default persona"),
          roles.map(role => {
            let active = role == d.role
            @html.button(
              type_="button",
              attrs=@html.Attrs::build().aria_pressed(active.to_string()),
              on_click=send(Edit(Role(role))),
              role.label(),
            )
          }),
        ),
      )
      let emphasis = match d.role {
        Engineer =>
          "See your assignments first and find capabilities you can reuse."
        EngineeringLead =>
          "See stuck runs first, then assignments and pull requests."
        Architect => "See components and linked decisions first."
        ProductOwner => "See work linked to products and capabilities first."
        ProductDirector =>
          "See product-linked work, then off-plan and stuck runs."
        TeamLead => "See stuck runs, then assignments that need coordination."
        EngineeringDirector => "See work that is off plan or stuck first."
      }
      fields.push(
        @html.div(
          class="sample",
          attrs=@html.Attrs::build().aria_live("polite"),
          [
            @html.div(class="crumb", "Home › Today › " + d.role.label()),
            @html.strong(d.role.question()),
            @html.p(emphasis),
          ],
        ),
      )
      fields
    }
    Repository => {
      fields.push(
        setup_field(
          "Local folder",
          d.path,
          path => send(Edit(Path(path))),
          path=true,
        ),
      )
      fields.push(
        @html.p(
          "Registration stays on this computer. No checkout files change.",
        ),
      )
      fields
    }
    Factory => factory_fields(d, r, send)
    Catalog => fields
    People | Teams => directory_fields(step, d, r, send)
    Profile => profile_fields(model, d, r, send)
    ReviewSetup => fields
  }
}

///|
/// Only the registered repository and linked Product contribute to required progress.
fn setup_progress(s : @state.Setup) -> (Int32, Int32) {
  let required : ReadOnlyArray[SetupStep] = [Repository, Catalog]
  (
    required.iter().filter(v => s.saved(v) is Some(_)).count(),
    required.length(),
  )
}

///|
fn setup_step_row(
  s : @state.Setup,
  step : SetupStep,
  send : (SetupEvent) -> @cmd.Cmd,
) -> @html.Html {
  let info = step_info(step)
  let saved = s.saved(step)
  let draft = s.edits.iter().any(e => e.0 == step) ||
    s.staged.iter().any(row => @state.advice_step(row) == step)
  let required = (step is Repository || step is Catalog) && saved is None
  let detail = if draft {
    "Draft · Review before saving"
  } else if saved is Some(value) {
    value
  } else if s.skipped(step) {
    "Skipped for now"
  } else if s.account_view {
    info.1
  } else if required {
    "Required"
  } else {
    "Optional"
  }
  let attrs = @html.Attrs::build()
  @html.button(
    type_="button",
    class=if required { "step mc-required-step" } else { "step" },
    disabled=s.pending,
    attrs=if s.screen == Some(step) {
      attrs.aria_current("step")
    } else {
      attrs
    },
    on_click=send(Go(step)),
    [
      if saved is Some(_) && !draft {
        @html.span(class="circle done", @assets.decorative_icon(Check, size=Sm))
      } else {
        @html.span(class="circle", "")
      },
      @html.span(class="mc-step-info", [
        @html.b(info.0),
        if required && (draft || s.skipped(step)) {
          @html.span(class="mc-required", "Required")
        } else {
          @html.nothing
        },
        @html.small(detail),
      ]),
      if s.screen is Some(_) {
        @html.nothing
      } else {
        @assets.decorative_icon(ChevronRight, size=Lg)
      },
    ],
  )
}

///|
fn setup_head(s : @state.Setup, send : (SetupEvent) -> @cmd.Cmd) -> @html.Html {
  let project = s.report.bind(r => r.project.map(p => p.id))
  @html.div(class="head", [
    if s.account_view {
      @html.span(class="crumb", "Account")
    } else if s.screen is Some(_) {
      @html.button(
        class="link",
        type_="button",
        disabled=s.pending,
        on_click=send(Checklist),
        [
          @assets.decorative_icon(ChevronLeft, size=Sm),
          @html.text("Setup checklist"),
        ],
      )
    } else {
      @html.nothing
    },
    if !s.account_view && s.report is Some(_) && !s.draft.github.active() {
      @html.button(
        type_="button",
        class="link push",
        disabled=s.pending,
        on_click=send(Assist(Open)),
        [@assets.decorative_icon(Bot, size=Sm), @html.text("Assist setup")],
      )
    } else {
      @html.nothing
    },
    if s.panel is Manual(_) {
      setup_button("Back to suggestions", send(Assist(Back)))
    } else {
      @html.nothing
    },
    @html.button(
      class="link",
      type_="button",
      disabled=s.pending,
      on_click=send(
        if s.account_view || (s.problem is Some(_) && s.report is None) {
          Close
        } else {
          Save(Skip({ project, step: "later", }), None)
        },
      ),
      if s.draft.source_read is Some(_) {
        "Return to work"
      } else if s.account_view {
        "Close Account"
      } else {
        "Finish later"
      },
    ),
  ])
}

///|
fn setup_help() -> @html.Html {
  @html.div(class="foot", [
    @html.details([
      @html.summary("Set up in the CLI"),
      @html.p(
        "Run mission-control setup to resume, mission-control setup . to register this folder, or mission-control setup --status to review saved choices.",
      ),
    ]),
    @html.details([
      @html.summary("What is a perspective?"),
      @html.p(@app.perspective_guide),
    ]),
  ])
}

///|
fn setup_overview(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let s = model.setup
  guard s.report is Some(r) else {
    return @html.div(class="mc-setup mc-setup-overview", [
      if s.problem is Some(text) {
        @html.p(attrs=@html.Attrs::build().role("alert"), text)
      } else {
        @html.p(attrs=@html.Attrs::build().role("status"), "Reading setup…")
      },
    ])
  }
  project_setup(model, r, ReviewSetup, emit)
}

///|
fn setup_checklist(
  model : Model,
  emit : @cmd.Emit[Msg],
  screen : SetupStep?,
) -> @html.Html {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  if model.demo_project() is Some(demo) {
    return @html.div(class="mc-setup mc-setup-overview", [
      @html.h2("Project"),
      repository_actions(model, emit),
      if s.report is Some(r) && r.project.map(p => p.id) == Some(demo.id) {
        setup_review(r, s.persona())
      } else {
        @html.nothing
      },
    ])
  }
  if s.panel.visible() {
    return setup_assist_view(s, event => send(Assist(event)))
  }
  guard screen is Some(step) else { return setup_overview(model, emit) }
  let r : @app.SetupReport = s.report.unwrap_or({
    data: @app.SetupData::empty(),
    first_use: false,
    verified: None,
    creation: None,
    discovery: "",
    workspace: None,
    project: None,
    overviews: [],
    catalog: [],
    repo_setup: None,
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    notice: None,
  })
  if !s.account_view && step is (ReviewSetup | Catalog) {
    return project_setup(model, r, step, emit)
  }
  let project = r.project.map(p => p.id)
  let steps : ReadOnlyArray[SetupStep] = if s.account_view {
    [Profile, Teams, Role, People]
  } else {
    SetupStep::steps()
  }
  let picker = @html.div(
    class="mc-setup-compact",
    setup_choice(
      if s.account_view {
        "Account section"
      } else {
        "Setup step"
      },
      steps.iter().to_array(),
      step,
      v => {
        if s.staged.iter().any(row => @state.advice_step(row) == v) {
          step_info(v).0 + " · Draft"
        } else {
          step_info(v).0
        }
      },
      v => send(Go(v)),
    ),
  )
  let mut index = 0
  for i, v in steps {
    if v == step {
      index = i
    }
  }
  let navigation = @html.aside(
    [
      if s.account_view {
        @html.fragment([@html.h3("Account"), @html.p("Personal settings")])
      } else {
        @html.h3("Setup steps")
      },
      picker,
      ..steps.iter().map(v => setup_step_row(s, v, send)).to_array(),
      if s.account_view {
        setup_button("Setup checklist", send(Checklist))
      } else {
        @html.nothing
      },
    ],
  )
  let next = steps.get(index + 1)
  let fields = setup_form(model, step, s.draft, r, send)
  let (_, _, scope, heading, hint, label) = step_info(step)
  let d = s.draft
  let (title, desc, standard) = setup_caption(step, d, r, heading, hint, label)
  let button = if step is Profile {
    match d.github {
      ReadForm =>
        if d.reading is Some({ credential: Pat, .. }) {
          "Enter token"
        } else {
          "Verify identity"
        }
      ReviewReads(_, _) => "Check selected reads"
      Password => "Verify token"
      Selection(_) if d.phase is (Create | Inspect | Alone) => "Review link"
      ReviewLink(review) => review.confirmation()
      _ => ""
    }
  } else {
    standard
  }
  let back = if step is Profile { None } else { setup_back(step, d) }
  let welcome = step is Profile &&
    s.report is Some(_) &&
    d.phase is Start &&
    r.data.account is None &&
    !s.account_view
  let actions : Array[@html.Html] = []
  if step is Profile && d.github is ReviewLink({ disconnect: false, .. }) {
    actions.push(setup_button("Back", send(GitHub(Reselect))))
  } else if back is Some(_) || (index > 0 && !s.account_view) {
    actions.push(
      @html.button(
        class="back",
        type_="button",
        disabled=s.pending,
        on_click=send(
          match back {
            Some(phase) => Phase(phase)
            None => Go(steps[index - 1])
          },
        ),
        [@assets.decorative_icon(ChevronLeft, size=Sm), @html.text("Back")],
      ),
    )
  }
  if step is Profile && d.github.active() {
    if !(d.github is Busy(Confirm(..))) {
      if d.github is (ReviewReads(_, _) | ReadResult(_) | Password) &&
        d.reading is Some(_) {
        actions.push(
          setup_button(
            if d.github is ReadResult(_) {
              "Review and retry"
            } else {
              "Change selection"
            },
            send(RepositoryRead(Change)),
          ),
        )
      }
      actions.push(
        setup_button(
          if d.github is ReadResult(_) {
            "Done"
          } else {
            "Cancel"
          },
          send(GitHub(Cancel)),
        ),
      )
    }
  } else if step is Profile && s.report is None {
    // Refresh the unknown outcome before offering another link.
    ()
  } else if step is Profile && r.data.account is Some(_) && !s.account_view {
    actions.push(setup_button("Continue", send(Go(Role))))
  } else if step != ReviewSetup && !s.account_view && !(d.phase is Saved) {
    actions.push(
      @html.button(
        type_="button",
        disabled=s.pending,
        on_click=send(
          Save(
            Skip({
              project: if step is Role ||
                step is Repository ||
                step is Teams ||
                step is Profile {
                None
              } else {
                project
              },
              step: step.key(),
            }),
            next,
          ),
        ),
        "Skip for now",
      ),
    )
  }
  if button != "" {
    actions.push(
      @rui.button(type_="submit", class="primary", disabled=s.pending, [
        @html.span(button),
        @assets.decorative_icon(ChevronRight, size=Sm),
      ]),
    )
  }
  let intro = match r.project {
    None => @html.nothing
    Some(p) =>
      @html.div(class="intro mc-project-intro", [
        @html.h1("Welcome to " + p.name),
        @html.p(r.discovery),
        @html.p(
          s
          .saved(Catalog)
          .map(n => "Linked to " + n + ".")
          .unwrap_or("No product is linked yet.") +
          s.saved(Role).map(n => " Kept your " + n + " persona.").unwrap_or(""),
        ),
      ])
  }
  let layout = if s.account_view {
    "mc-setup"
  } else {
    "mc-setup mc-setup-editor"
  }
  @html.div(class="mc-setup-scroll", [
    @html.div(class=layout, [
      setup_head(s, send),
      if s.account_view {
        @html.div(class="intro", @html.h1("Account"))
      } else {
        intro
      },
      @html.div(class="split", [
        navigation,
        @html.form(
          class=if step is Profile &&
            d.phase is Start &&
            r.data.account is Some(_) {
            "section mc-profile-section"
          } else {
            "section"
          },
          on_submit=if button == "" || s.pending {
            @cmd.none
          } else {
            send(Submit(step, next))
          },
          [
            if step is Profile &&
              d.phase is Start &&
              r.data.person() is Some(person) {
              @html.div(class="mc-setup-person", [
                @html.span(
                  class="mc-setup-avatar",
                  @state.profile_initials(person.name),
                ),
                @html.div([
                  @html.strong(person.label()),
                  @html.p(
                    s
                    .persona()
                    .map(p => p.label() + " persona")
                    .unwrap_or("Choose a default persona"),
                  ),
                ]),
              ])
            } else {
              @html.div(class="crumb", scope)
            },
            @html.h2(
              id="mc-setup-heading",
              attrs=@html.Attrs::build().tabindex(-1),
              if welcome {
                "Welcome to Mission Control"
              } else {
                title
              },
            ),
            @html.p(
              if welcome {
                "Connect your GitHub identity to your Account. You can return from Home. A Product association is required for Project setup."
              } else {
                desc
              },
            ),
            if s.staged
              .iter()
              .find_first(row => @state.advice_step(row) == step)
              is Some(row) &&
              (step is Profile || step is Teams) &&
              !d.github.active() {
              @html.p(class="sample", row.preview(r))
            } else {
              @html.nothing
            },
            if step is Repository || welcome {
              repository_actions(model, emit)
            } else {
              @html.nothing
            },
            ..fields,
            if step is People {
              @html.p(
                class="note",
                "Shared across projects in this instance. No repository files change.",
              )
            } else {
              @html.nothing
            },
            if s.problem is Some(text) {
              @html.p(attrs=@html.Attrs::build().role("alert"), text)
            } else {
              @html.nothing
            },
            if r.notice is Some(text) && step is Factory {
              @html.p(text)
            } else {
              @html.nothing
            },
            @html.div(class="actions", actions),
          ],
        ),
      ]),
      setup_help(),
    ]),
  ])
}

///|
/// The shared catalog and saved setup records in Linked Data.
pub fn config_records(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.demo_project() is Some(_) {
    return @html.div(class="mc-setup-entry", [
      @html.h2("Orbit Calendar · Local demo"),
      @html.p("Sample product and roadmap"),
    ])
  }
  let s = model.setup
  let body : Array[@html.Html] = []
  body.push(@html.h2(@state.StripItem::Products.label()))
  body.push(
    @html.p("Product catalog · Shared across projects in this instance"),
  )
  if s.problem is Some(text) {
    body.push(@html.p(attrs=@html.Attrs::build().role("alert"), text))
  }
  if s.report is Some(r) {
    body.push(
      @html.details(open=true, [
        @html.summary("Your setup"),
        setup_review(r, s.persona()),
      ]),
    )
    if model.products_selection is LandscapeGraph {
      for link in r.data.products {
        let location = model.projects
          .unwrap_or([])
          .iter()
          .find_first(p => Some(p.id) == link.project)
        body.push(
          @html.div(class="setup-links", [
            setup_line(
              Package,
              product_label(link.product),
              link.component.unwrap_or(""),
            ),
            if link.product.source is Some(source) &&
              r.associations.node(link.product) is Some(_) {
              setup_button("Open in Studio", emit(SetupChanged(Studio(source))))
            } else {
              @html.nothing
            },
            if location is Some(p) {
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(ActionChosen(OpenProject(p))),
                "Open " + p.name,
              )
            } else {
              @html.nothing
            },
          ]),
        )
      }
    }
  }
  let buttons = [
    @rui.button(
      id="mc-open-setup",
      disabled=s.pending,
      size=Sm,
      variant=Outline,
      on_click=emit(SetupChanged(Begin(Catalog))),
      "Product association",
    ),
  ]
  buttons.push(
    @rui.button(
      size=Sm,
      variant=Outline,
      on_click=emit(ActionChosen(SelectStripItem(People))),
      "Open People",
    ),
  )
  body.push(@html.div(class="setup-links", buttons))
  @html.div(class="mc-setup-entry", body)
}
