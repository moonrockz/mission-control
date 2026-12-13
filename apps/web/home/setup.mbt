///|
using @state {type SetupStep, type SetupDraft, type SetupEvent}

///|
fn step_info(
  step : SetupStep,
) -> (String, String, String, String, String, String) {
  match step {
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
    Catalog =>
      (
        "Product catalog", "Products · Trace code", "Config DB › Product catalog",
        "What does this repo build?", "Link an existing product or create one. A component can show which part this repo provides.",
        "Save product",
      )
    People =>
      (
        "People & teams", "Home · Find owners", "Config DB › People & structure",
        "Connect people and teams", "Add a record on its own or choose how it relates to your work.",
        "Save record",
      )
    ReviewSetup =>
      (
        "Review setup", "See what’s available", "Home", "Ready to explore", "Here’s what your setup makes available. You can return to any skipped step from Home.",
        "Go to Home",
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
      setup_line(Folder, p.name, "Browse the workspace in Knowledge and Intent"),
    )
  }
  for l in r.links() {
    lines.push(
      setup_line(
        Package,
        l.product.name,
        l.component
        .map(c => "Includes " + c)
        .unwrap_or("Available in the product catalog"),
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
fn setup_text(text : String) -> String? {
  let text = text.trim().to_owned()
  if text.is_empty() {
    None
  } else {
    Some(text)
  }
}

///|
fn product_label(p : @app.SetupProduct) -> String {
  p.label()
}

///|
fn setup_form(
  step : SetupStep,
  d : SetupDraft,
  r : @app.SetupReport,
  send : (SetupEvent) -> @cmd.Cmd,
) -> (Array[@html.Html], @app.SetupAction) {
  let fields : Array[@html.Html] = []
  let project = r.project.map(p => p.id)
  match step {
    Role => {
      let roles : Array[@state.HomePersona] = [
        Engineer,
        EngineeringLead,
        Architect,
        ProductOwner,
        EngineeringDirector,
      ]
      fields.push(
        @html.div(
          class="rolegrid",
          attrs=@html.Attrs::build().role("group").aria_label("Default persona"),
          roles.map(role => {
            let active = role == d.role
            @html.button(
              type_="button",
              attrs=@html.Attrs::build().aria_pressed(active.to_string()),
              on_click=send(Edit({ ..d, role, })),
              [
                if active {
                  @assets.decorative_icon(Check, size=Sm)
                } else {
                  @html.nothing
                },
                @html.text(role.label()),
              ],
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
      (fields, Persona(d.role.key()))
    }
    Repository => {
      fields.push(
        setup_field(
          "Local folder",
          d.path,
          path => send(Edit({ ..d, path, })),
          path=true,
        ),
      )
      fields.push(
        @html.p(
          "Registration stays on this computer. No checkout files change.",
        ),
      )
      (fields, Register(d.path))
    }
    Catalog => {
      let choices = r.choices()
      if !choices.is_empty() {
        fields.push(
          setup_choice(
            "Product catalog",
            [false, true],
            d.existing is Some(_),
            found => {
              if found {
                "Link an existing product"
              } else {
                "Create a product"
              }
            },
            found => {
              send(
                Edit({
                  ..d,
                  existing: if found {
                    choices.get(0)
                  } else {
                    None
                  },
                }),
              )
            },
          ),
        )
      }
      let product : @app.SetupProduct = match d.existing {
        Some(p) => {
          fields.push(
            setup_choice("Existing product", choices, p, product_label, v => {
              send(Edit({ ..d, existing: Some(v), }))
            }),
          )
          p
        }
        None => {
          fields.push(
            setup_field("Product name", d.product, product => {
              send(Edit({ ..d, product, }))
            }),
          )
          { name: d.product, source: None, }
        }
      }
      fields.push(
        setup_field(
          "Component (optional)",
          d.component,
          component => send(Edit({ ..d, component, })),
          optional=true,
        ),
      )
      let component = setup_text(d.component)
      let name = setup_text(product.name).unwrap_or("New product")
      let lines = [
        setup_line(
          Package,
          name,
          component.map(c => "includes " + c).unwrap_or(""),
        ),
      ]
      if r.project is Some(p) {
        lines.push(
          setup_line(Branch, p.name, "provides " + component.unwrap_or(name)),
        )
      }
      fields.push(@html.div(class="sample", lines))
      (fields, Product({ product, component, project, }))
    }
    People => {
      let parties : Array[@app.Party?] = [None]
      for link in r.data.records {
        if !parties.contains(Some(link.party)) {
          parties.push(Some(link.party))
        }
      }
      let party : @app.Party = {
        kind: d.kind,
        name: d.name,
        identifier: setup_text(d.identifier),
      }
      if parties.length() > 1 {
        fields.push(
          setup_choice(
            "Record",
            parties,
            if parties.contains(Some(party)) {
              Some(party)
            } else {
              None
            },
            p => {
              p
              .map(v => v.kind.label() + " · " + v.label())
              .unwrap_or("Add a record")
            },
            p => {
              match p {
                Some(v) =>
                  send(
                    Edit({
                      ..d,
                      kind: v.kind,
                      name: v.name,
                      identifier: v.identifier.unwrap_or(""),
                    }),
                  )
                None => send(Edit({ ..d, name: "", identifier: "", }))
              }
            },
          ),
        )
      }
      fields.push(
        setup_choice(
          "Record type",
          @app.PartyKind::all().iter().to_array(),
          d.kind,
          k => k.label(),
          kind => send(Edit({ ..d, kind, identifier: "", })),
        ),
      )
      fields.push(
        setup_field("Name", d.name, name => send(Edit({ ..d, name, }))),
      )
      if d.kind is Individual {
        fields.push(
          setup_field(
            "Identifier for same-name people (optional)",
            d.identifier,
            identifier => send(Edit({ ..d, identifier, })),
            optional=true,
          ),
        )
      }
      let products = r.data.linked_products()
      let relations = ["No relationship", "Member of a team", "Part of a group"]
      if !products.is_empty() {
        relations.push("Owns this product")
      }
      fields.push(
        setup_choice(
          "Relationship (optional)",
          relations,
          d.relationship,
          v => v,
          relationship => send(Edit({ ..d, relationship, })),
        ),
      )
      let relation : @app.PartyRelation? = match d.relationship {
        "Owns this product" if !products.is_empty() => {
          let selected = d.owner_product.unwrap_or(
            products[products.length() - 1],
          )
          fields.push(
            setup_choice("Product", products, selected, product_label, p => {
              send(Edit({ ..d, owner_product: Some(p), }))
            }),
          )
          Some(Owns(selected))
        }
        "Member of a team" | "Part of a group" => {
          let team = d.relationship == "Member of a team"
          if !team {
            fields.push(
              setup_choice(
                "Group type",
                @app.PartyKind::all()
                .iter()
                .filter(k => k != Individual)
                .to_array(),
                d.group,
                k => k.label(),
                group => send(Edit({ ..d, group, })),
              ),
            )
          }
          fields.push(
            setup_field(
              if team {
                "Team name"
              } else {
                "Group name"
              },
              d.related,
              related => send(Edit({ ..d, related, })),
            ),
          )
          let target : @app.Party = {
            kind: if team {
              Team
            } else {
              d.group
            },
            name: d.related,
            identifier: None,
          }
          if team {
            Some(MemberOf(target))
          } else {
            Some(PartOf(target))
          }
        }
        _ => None
      }
      let link : @app.PartyLink = { party, relation, }
      fields.push(
        @html.div(class="sample", [
          setup_line(
            Layers,
            if party.name == "" {
              party.kind.label()
            } else {
              ""
            },
            if relation is None {
              party.label() + " will be added to Config DB"
            } else {
              link.summary()
            },
          ),
        ]),
      )
      (fields, Record(link))
    }
    ReviewSetup => (fields, Status)
  }
}

///|
fn setup_checklist(
  model : Model,
  emit : @cmd.Emit[Msg],
  step : SetupStep,
) -> @html.Html {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  let r : @app.SetupReport = s.report.unwrap_or({
    data: @app.SetupData::empty(),
    discovery: "",
    workspace: None,
    project: None,
    catalog: [],
    notice: None,
  })
  let project = r.project.map(p => p.id)
  let steps = SetupStep::steps()
  let count = steps.iter().filter(v => s.saved(v) is Some(_)).count()
  let nav = [
    @html.h3("Setup checklist"),
    @html.p("\{count} of 4 saved · Resume anytime"),
  ]
  let mut index = 0
  for i, v in steps {
    if v == step {
      index = i
    }
    let info = step_info(v)
    let saved = s.saved(v)
    let detail = saved.unwrap_or(
      if s.skipped(v) {
        "Skipped for now"
      } else {
        info.1
      },
    )
    let attrs = @html.Attrs::build()
    nav.push(
      @html.button(
        type_="button",
        class="step",
        disabled=s.pending,
        attrs=if v == step { attrs.aria_current("step") } else { attrs },
        on_click=send(Go(v)),
        [
          if saved is Some(_) {
            @html.span(
              class="circle done",
              @assets.decorative_icon(Check, size=Sm),
            )
          } else {
            @html.span(class="circle", "")
          },
          @html.span([@html.b(info.0), @html.small(detail)]),
        ],
      ),
    )
  }
  let next = steps.get(index + 1)
  let (fields, action) = setup_form(step, s.draft, r, send)
  let (_, _, scope, title, desc, button) = step_info(step)
  let standalone = step is Catalog && r.project is None
  let actions : Array[@html.Html] = []
  if index > 0 {
    actions.push(
      @html.button(
        class="back",
        type_="button",
        disabled=s.pending,
        on_click=send(Go(steps[index - 1])),
        [@assets.decorative_icon(ChevronLeft, size=Sm), @html.text("Back")],
      ),
    )
  }
  if step != ReviewSetup {
    actions.push(
      @html.button(
        type_="button",
        disabled=s.pending,
        on_click=send(
          Save(
            Skip({
              project: if step is Role || step is Repository {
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
  actions.push(
    @rui.button(type_="submit", class="primary", disabled=s.pending, [
      @html.text(button),
      @assets.decorative_icon(ChevronRight, size=Sm),
    ]),
  )
  let intro = match r.project {
    None =>
      @html.div(class="intro", [
        @html.h1("Welcome to Mission Control"),
        @html.p("Start with what you know. Skip any step and resume from Home."),
      ])
    Some(p) =>
      @html.div(class="intro", [
        @html.div(class="crumb", [
          @assets.decorative_icon(Branch, size=Sm),
          @html.text(r.workspace.map(ws => ws.path).unwrap_or(p.path)),
        ]),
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
  @html.div(class="mc-today mc-setup-scroll", [
    @html.div(class="mc-setup", [
      @html.div(class="head", [
        @html.span(class="crumb", "Home › Setup"),
        @html.button(
          class="link",
          type_="button",
          disabled=s.pending,
          on_click=send(
            if s.problem is Some(_) {
              Close
            } else {
              Save(Skip({ project, step: "later", }), None)
            },
          ),
          "Finish later",
        ),
      ]),
      intro,
      @html.div(class="split", [
        @html.aside(nav),
        @html.form(
          class="section",
          on_submit=send(
            if step is ReviewSetup {
              Close
            } else {
              Save(action, next)
            },
          ),
          [
            @html.div(class="crumb", scope),
            @html.h2(
              id="mc-setup-heading",
              attrs=@html.Attrs::build().tabindex(-1),
              if standalone {
                "Set up a product"
              } else {
                title
              },
            ),
            @html.p(
              if standalone {
                "Start with a product and link its repository later."
              } else {
                desc
              },
            ),
            ..fields,
            if step is ReviewSetup {
              setup_review(r, s.persona())
            } else {
              @html.nothing
            },
            if step is Catalog || step is People {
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
            if r.notice is Some(text) && step is Catalog {
              @html.p(text)
            } else {
              @html.nothing
            },
            @html.div(class="actions", actions),
          ],
        ),
      ]),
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
      ]),
    ]),
  ])
}

///|
/// The same records remain available on Home and in Config DB.
pub fn config_records(
  model : Model,
  emit : @cmd.Emit[Msg],
  catalog~ : Bool = false,
) -> @html.Html {
  let s = model.setup
  let body : Array[@html.Html] = []
  let first = s.saved(Role) is None &&
    !s.skipped(Role) &&
    !s.skipped(ReviewSetup)
  if catalog {
    body.push(@html.h2("Config DB"))
    body.push(
      @html.p(
        "Product catalog · People & structure · Shared across projects in this instance",
      ),
    )
  } else if first {
    body.push(@html.h2("Welcome to Mission Control"))
    body.push(
      @html.p("Start with what you know. Skip any step and resume from Home."),
    )
  }
  if s.problem is Some(text) {
    body.push(@html.p(attrs=@html.Attrs::build().role("alert"), text))
  }
  if s.report is Some(r) {
    if !catalog &&
      r.project is Some(p) &&
      s.saved(Catalog) is None &&
      !s.skipped(Catalog) &&
      !s.skipped(ReviewSetup) {
      body.push(
        @html.p(
          "Welcome to " +
          p.name +
          ". " +
          r.discovery +
          ". No product is linked yet.",
        ),
      )
    }
    if catalog || !r.data.products.is_empty() || !r.data.records.is_empty() {
      body.push(
        @html.details(open=catalog, [
          @html.summary("Your setup"),
          setup_review(r, s.persona()),
        ]),
      )
    }
    if catalog {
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
      on_click=emit(
        SetupChanged(Begin(if catalog { Catalog } else { s.next_step() })),
      ),
      if catalog {
        "Set up a product"
      } else if first {
        "Open setup checklist"
      } else {
        "Resume setup"
      },
    ),
  ]
  if catalog {
    buttons.push(
      @rui.button(
        size=Sm,
        variant=Outline,
        on_click=emit(SetupChanged(Begin(People))),
        "People & structure",
      ),
    )
  }
  body.push(@html.div(class="setup-links", buttons))
  @html.div(class="mc-setup-entry", body)
}
