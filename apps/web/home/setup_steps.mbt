///|
fn setup_button(label : String, action : @cmd.Cmd) -> @html.Html {
  @html.button(type_="button", class="link", on_click=action, label)
}

///|
fn setup_option(
  icon : @assets.Icon,
  title : String,
  detail : String,
  action : @cmd.Cmd,
) -> @html.Html {
  @html.button(type_="button", class="mc-setup-choice", on_click=action, [
    @assets.decorative_icon(icon, size=Sm),
    @html.span([@html.b(title), @html.small(detail)]),
    @assets.decorative_icon(ChevronRight, size=Sm),
  ])
}

///|
fn setup_back(
  step : @state.SetupStep,
  d : @state.SetupDraft,
) -> @state.SetupPhase? {
  match (step, d.phase) {
    (_, Start | Saved) => None
    (Catalog, Confirm) =>
      if d.existing is Some(_) {
        Some(Configure)
      } else {
        Some(Create)
      }
    (Profile, Confirm) =>
      if d.selected is Some(_) {
        Some(Find)
      } else {
        Some(Create)
      }
    (People, Confirm) => Some(Configure)
    (People, Own) => Some(Inspect)
    (Teams, Confirm) => Some(Start)
    (People, Configure) =>
      if d.selected is Some(_) {
        Some(Inspect)
      } else {
        Some(Create)
      }
    (_, Inspect) | (Profile, Create) | (Catalog, Configure) => Some(Find)
    _ => Some(Start)
  }
}

///|
fn setup_caption(
  step : @state.SetupStep,
  d : @state.SetupDraft,
  r : @app.SetupReport,
  title : String,
  hint : String,
  label : String,
) -> (String, String, String) {
  match (step, d.phase) {
    (Profile, _) if d.reading is Some(_) =>
      (
        "Check a repository", "Check list access only. This does not open a specific item, import work or change permissions.",
        "",
      )
    (Profile, Disconnect(_)) =>
      (
        "Disconnect identity", "Your Individual, teams and responsibilities stay in Config DB.",
        "Disconnect identity",
      )
    (Profile, Find) =>
      (
        "Find your directory record", "Choose your own Individual, create one or link without a record.",
        "",
      )
    (Profile, Inspect) =>
      (
        "Is this your Individual?", "Check the identifier and memberships before you continue.",
        "Review link",
      )
    (Profile, Alone) =>
      (
        "Link to your Account", "Check the GitHub login and ID before you continue.",
        "Review link",
      )
    (Profile, Create) =>
      (
        "Create my directory record", "This record is for you. Use People & teams to add a colleague.",
        "Review link",
      )
    (Profile, Confirm) =>
      (
        "Confirm your link", "Check that this GitHub login is yours. A link grants no permissions.",
        "This is me · Link identity",
      )
    (Profile, _) if r.data.account is Some(_) =>
      (
        "My profile", "Your verified identities and your own Individual, if you chose one.",
        "",
      )
    (Teams, _) if r.data.person() is None =>
      ("My teams", "Choose your Individual to manage your memberships.", "")
    (Factory, _) if r.project is None || r.workspace is None =>
      (title, hint, "")
    (Factory, Confirm) if r.factory_preview is Some(p) && p.refusals.is_empty() =>
      (
        "Review repository files", "Check every file before writing to this checkout.",
        "Apply to repository",
      )
    (Factory, Confirm) =>
      (
        "Cannot apply yet", "Resolve the reported refusals before installing.", "",
      )
    (Factory, Saved) =>
      (
        "Skills & factory installed", "Managed skills, locks, and LF rules are active in this checkout.",
        "",
      )
    (Catalog, _) if r.project is None => (title, hint, "")
    (Catalog, Start) => (title, hint, "")
    (Catalog, Find) =>
      (
        "Choose an existing product", "Inspect a name or select a product to review the link.",
        "",
      )
    (Catalog, Inspect) =>
      (
        "Product Studio · Overview", "Check the source before selecting this product.",
        "",
      )
    (Catalog, Create) =>
      (
        "Create a product", "Add requirements and a charter later in Studio.", "Review product",
      )
    (Catalog, Configure) =>
      (
        "Link a product", "Choose how this repository contributes.", "Review link",
      )
    (Catalog, Confirm) if d.existing is Some(_) =>
      (
        "Review repository link", "Only the instance link changes. No checkout files change.",
        "Link product",
      )
    (Catalog, Confirm) =>
      (
        "Review product and link", "Check every file before writing to this checkout.",
        "Create product and link",
      )
    (Catalog, Saved) =>
      (
        "Product linked", "Manage the saved document in Studio or continue to People & teams.",
        "",
      )
    (People, Start | Find) =>
      (
        r
        .links()
        .get(0)
        .map(l => "Who works on " + l.product.name + "?")
        .unwrap_or("People and teams"),
        "Open a record to see its relationships. A colleague gets no login or invitation.",
        "",
      )
    (People, Create) =>
      (
        if d.kind is Individual {
          "Create an Individual"
        } else {
          "Create a " + d.kind.label()
        },
        "Use an identifier to distinguish people who share a name.",
        "Choose relationships",
      )
    (People, Inspect) =>
      (d.person().label(), d.kind.label() + " in Config DB", "")
    (People, Own) =>
      (
        "Is this you?", "Your Account names this record as your Individual. Your linked identities stay. This choice grants no permissions.",
        "This is me",
      )
    (People, Configure) =>
      (
        d.person().label(),
        "Select relationships to add or remove. Ownership is a separate choice.",
        "Review changes",
      )
    (People | Teams, Confirm) =>
      (
        "Review changes", "Check the changes to Config DB before saving.", "Save changes",
      )
    (People | Teams, Saved) =>
      (
        "Saved in Config DB", "Membership and ownership do not change permissions.",
        "",
      )
    _ => (title, hint, label)
  }
}

///|
fn person_fields(
  d : @state.SetupDraft,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  [
    setup_field("Name", d.name, v => send(Edit(Name(v)))),
    setup_field(
      "Identifier (optional)",
      d.identifier,
      v => send(Edit(Identifier(v))),
      optional=true,
    ),
  ]
}

///|
fn directory_list(
  d : @state.SetupDraft,
  data : @app.SetupData,
  personal : Bool,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let rows = [
    setup_field(
      "Search the directory",
      d.search,
      v => send(Edit(Search(v))),
      optional=true,
    ),
  ]
  for p in data.parties() {
    if personal && !(p.kind is Individual) {
      continue
    }
    if !@state.finds(d.search, p.label(), [p.kind.label()]) &&
      !d.search.is_empty() {
      continue
    }
    rows.push(
      setup_option(
        Layers,
        p.label(),
        p.kind.label() + " · View",
        send(Choose(p)),
      ),
    )
  }
  if rows.length() == 1 {
    rows.push(@html.p(class="note", "No matching records."))
  }
  rows
}

///|
fn relationships(data : @app.SetupData, p : @app.Party) -> @html.Html {
  let rows = [setup_line(Layers, p.kind.label(), p.label())]
  for edge in data.records {
    if (edge.touches(p) && edge.relation is Some(_)) ||
      (edge.relation is Some(Holds(position)) && position.group == p) ||
      edge.relation == Some(PartOf(p)) {
      rows.push(@html.p(edge.summary()))
    }
  }
  @html.div(class="sample", rows)
}

///|
fn profile_fields(
  model : Model,
  d : @state.SetupDraft,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let fields : Array[@html.Html] = []
  if d.github.active() {
    return github_fields(model.instance, d, r, send)
  }
  if d.github is Result(text) {
    fields.push(@html.p(attrs=@html.Attrs::build().role("status"), text))
  }
  if model.setup.report is None {
    if model.setup.pending {
      fields.push(
        @html.p(
          attrs=@html.Attrs::build().role("status"),
          "Checking Account status…",
        ),
      )
    } else {
      fields.push(
        @html.p(
          "Account status is unknown. Check the current link before trying again.",
        ),
      )
      fields.push(
        setup_button("Retry Account status", send(Save(Status, Some(Profile)))),
      )
    }
    return fields
  }
  if d.source_read is Some((repo, _)) {
    fields.push(
      @html.p(
        "Choose Check a repository beside a linked login for " +
        repo.to_string() +
        ".",
      ),
    )
  }
  fields.append(github_methods(model, send))
  if r.data.account is Some(a) {
    let identities = [@html.h3("Identities")]
    if a.identities.is_empty() {
      identities.push(@html.p("No linked identities."))
    }
    for id in a.identities {
      identities.push(
        @html.div(class="flow", [
          @html.b("GitHub · @" + id.login),
          @html.small("ID " + id.id + " · Verified at link time"),
          setup_button("Check a repository", send(RepositoryRead(Start(id)))),
          setup_button("Disconnect", send(GitHub(Disconnect(id.id)))),
        ]),
      )
    }
    if a.person is Some(person) {
      identities.push(
        @html.div(class="flow", [
          @assets.decorative_icon(Layers, size=Sm),
          @html.b(person.label()),
          @html.small("Individual · Confirmed by you"),
          setup_button("View record", send(ViewRecord(person))),
          setup_button("Change", send(Go(People))),
        ]),
      )
    } else {
      identities.push(
        setup_option(
          Layers,
          "Choose your Individual",
          "Optional. Shows your teams and responsibilities",
          send(Go(People)),
        ),
      )
    }
    fields.push(@html.div(class="sample", identities))
    // Roles, products and teams belong to a directory record.
    guard a.person is Some(person) else { return fields }
    for link in r.data.records {
      if link.party == person && link.relation is Some(Holds(position)) {
        fields.push(
          setup_line(Target, position.role.label(), position.group.label()),
        )
      }
    }
    fields.push(@html.h3("Direct responsibilities"))
    if !r.data.records
      .iter()
      .any(l => l.party == person && l.relation is Some(Owns(_))) {
      fields.push(@html.p("No products owned directly."))
    }
    for edge in r.data.records {
      if edge.party == person && edge.relation is Some(Owns(product)) {
        fields.push(setup_line(Package, product.name, "Direct owner"))
      }
    }
    fields.push(
      setup_option(
        Layers,
        "My teams",
        "Manage membership and see team responsibilities",
        send(Go(Teams)),
      ),
    )
    for edge in r.data.records {
      if edge.party == person && edge.relation is Some(MemberOf(team)) {
        let owned = r.data.records
          .iter()
          .filter_map(l => {
            match l.relation {
              Some(Owns(product)) if l.party == team => Some(product.name)
              _ => None
            }
          })
          .to_array()
        fields.push(
          setup_option(
            Layers,
            team.label(),
            if owned.is_empty() {
              "View team"
            } else {
              "Owns " + owned.join(", ")
            },
            send(ViewRecord(team)),
          ),
        )
      }
    }
    fields.push(
      setup_option(
        Target,
        "Default persona",
        model.setup
        .persona()
        .map(p => p.label() + " · " + p.question())
        .unwrap_or("Choose a persona"),
        send(Go(Role)),
      ),
    )
  } else {
    fields.push(@html.h3("What gets connected?"))
    fields.push(
      setup_option(
        Layers,
        "Choose your Individual",
        "Optional. Choose your own Config DB record now or later",
        send(Go(People)),
      ),
    )
    fields.push(
      setup_line(
        Target,
        "Default persona",
        "Choose which work you see first on Today.",
      ),
    )
    fields.push(
      setup_button("Add a colleague in People & teams", send(Go(People))),
    )
  }
  fields.push(
    @html.p(
      class="note",
      "Use your own GitHub account. Git and Local display profiles only change the initials in the strip.",
    ),
  )
  fields
}

///|
fn directory_fields(
  standalone~ : Bool = false,
  step : @state.SetupStep,
  d : @state.SetupDraft,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let data = r.data
  let p = d.person()
  let fields : Array[@html.Html] = []
  if step is Teams && data.person() is None {
    return [setup_button("Choose your Individual", send(Go(People)))]
  }
  match d.phase {
    Start | Find if step is People => {
      fields.push(
        setup_option(
          Plus,
          "Add a person",
          "Create an Individual only",
          send(New(Individual)),
        ),
      )
      fields.push(
        setup_option(
          Layers,
          "Create a team",
          "Choose members after naming the team",
          send(New(Team)),
        ),
      )
      let groups : Array[@html.Html] = [@html.summary("Other groups")]
      for kind in @app.PartyKind::all() {
        if !(kind is Team || kind is Individual) {
          groups.push(setup_button("Create " + kind.label(), send(New(kind))))
        }
      }
      fields.push(@html.details(class="mc-setup-groups", groups))
      fields.append(directory_list(d, data, false, send))
    }
    Create => fields.append(person_fields(d, send))
    Inspect | Saved => {
      fields.push(relationships(data, p))
      if data.person() == Some(p) {
        fields.push(@html.p("This is your Individual."))
      } else if p.kind is Individual {
        fields.push(setup_button("This is me", send(Phase(Own))))
      }
      fields.push(setup_button("Edit relationships", send(Phase(Configure))))
      if standalone {
        return fields
      }
      if step is People {
        fields.push(setup_button("People and teams", send(Phase(Find))))
        fields.push(setup_button("Review setup", send(Go(ReviewSetup))))
      } else {
        fields.push(setup_button("Continue", send(Go(Repository))))
      }
    }
    Own => {
      fields.push(relationships(data, p))
      if data.person() is Some(before) {
        fields.push(setup_line(Layers, "Replaces", before.label()))
      }
    }
    Confirm => {
      let edit = d.directory(data)
      fields.push(relationships(data, p))
      if !data.has_party(p) {
        fields.push(setup_line(Plus, "Create", p.label()))
      }
      for l in edit.add {
        fields.push(setup_line(Plus, "Add", l.summary()))
      }
      for l in edit.remove {
        fields.push(setup_line(Layers, "Remove", l.summary()))
      }
    }
    _ => {
      fields.push(relationships(data, p))
      let options = data.relationships(p, memberships_only=step is Teams)
      if options.is_empty() {
        fields.push(
          @html.p("No relationships available. Create records first."),
        )
      }
      for
        category in [
          "Membership", "Direct product ownership", "Group structure", "Organizational roles",
        ] {
        let rows : Array[@html.Html] = []
        for l in options {
          let (section, text) = match l.relation {
            Some(MemberOf(team)) =>
              (
                "Membership",
                if team == p {
                  l.party.label()
                } else {
                  team.label()
                },
              )
            Some(Owns(product)) => ("Direct product ownership", product.label())
            Some(Holds(position)) =>
              (
                "Organizational roles",
                position.role.label() +
                " · " +
                position.group.label() +
                " (" +
                position.group.kind.label() +
                ")",
              )
            Some(PartOf(group)) =>
              ("Group structure", "Part of " + group.label())
            None => continue
          }
          if section != category {
            continue
          }
          let checked = data.records.contains(l) != d.toggled.contains(l)
          rows.push(
            @html.button(
              type_="button",
              class="mc-setup-toggle",
              attrs=@html.Attrs::build().aria_pressed(checked.to_string()),
              on_click=send(Toggle(l)),
              [
                if checked {
                  @assets.decorative_icon(Check, size=Sm)
                } else {
                  @assets.decorative_icon(Plus, size=Sm)
                },
                @html.text(text),
              ],
            ),
          )
        }
        if !rows.is_empty() {
          fields.push(@html.h3(category))
          fields.append(rows)
        }
      }
      if step is Teams {
        fields.push(
          setup_button("Create a team in People & teams", send(Go(People))),
        )
      }
    }
  }
  fields
}

///|
fn product_fields(
  d : @state.SetupDraft,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  guard r.project is Some(project) else {
    return [setup_button("Choose a repository", send(Go(Repository)))]
  }
  let fields : Array[@html.Html] = []
  match d.phase {
    Start | Saved => {
      for link in r.links() {
        fields.push(
          setup_line(
            Package,
            link.product.name,
            link.component.unwrap_or("Whole product"),
          ),
        )
        if link.product.source is Some(source) {
          fields.push(setup_button("Open in Studio", send(Studio(source))))
        }
      }
      fields.push(
        setup_option(
          Plus,
          "Create a product",
          "Review the Studio files before saving.",
          send(PickProduct(None, Create)),
        ),
      )
      fields.push(
        setup_option(
          Link,
          "Link an existing product",
          "Search and inspect the catalog.",
          send(Phase(Find)),
        ),
      )
      if !r.links().is_empty() {
        fields.push(
          setup_button("Continue to People & teams", send(Go(People))),
        )
      }
    }
    Find => {
      fields.push(
        setup_field(
          "Search the product catalog",
          d.search,
          v => send(Edit(Search(v))),
          optional=true,
        ),
      )
      let mut count = 0
      for p in r.choices() {
        if !@state.finds(d.search, p.label(), []) {
          continue
        }
        count += 1
        fields.push(
          @html.div(class="flow", [
            setup_button(p.name, send(PickProduct(Some(p), Inspect))),
            @html.small(
              p.source
              .map(s => {
                s.target.project.short_id() +
                "/" +
                s.target.workspace.short_id() +
                " · " +
                s.bundle +
                s.document
              })
              .unwrap_or("Local record"),
            ),
            setup_button("Select", send(PickProduct(Some(p), Configure))),
          ]),
        )
      }
      if count == 0 {
        fields.push(@html.p("No matching products."))
      }
    }
    Inspect =>
      if d.existing is Some(p) {
        fields.push(setup_line(Package, p.name, p.label()))
        if r.overview(p) is Some(o) {
          fields.push(@html.p(o.description))
          fields.push(
            setup_line(Layers, "Studio owner", o.owner.unwrap_or("Unassigned")),
          )
          fields.push(
            setup_line(
              Package,
              "Components",
              if o.components.is_empty() {
                "None yet"
              } else {
                o.components.iter().to_array().join(", ")
              },
            ),
          )
        }
        for l in r.data.records {
          if l.relation is Some(Owns(owned)) && owned.same_product(p) {
            fields.push(setup_line(Layers, "Owner", l.party.label()))
          }
        }
        for l in r.data.products {
          if l.product.same_product(p) {
            fields.push(
              setup_line(
                Branch,
                l.component.unwrap_or("Whole product"),
                l.project.map(id => id.short_id()).unwrap_or("Local"),
              ),
            )
          }
        }
        fields.push(setup_button("Select product", send(Phase(Configure))))
        if p.source is Some(source) {
          fields.push(setup_button("Open in Studio", send(Studio(source))))
        }
      }
    Configure | Create => {
      if d.existing is Some(p) {
        fields.push(setup_line(Package, p.name, p.label()))
      } else {
        fields.push(
          setup_field("Product name", d.product, v => send(Edit(Product(v)))),
        )
        fields.push(
          setup_field(
            "Description (optional)",
            d.description,
            v => send(Edit(Description(v))),
            optional=true,
          ),
        )
        fields.push(
          setup_field(
            "Version (optional)",
            d.version,
            v => send(Edit(Version(v))),
            optional=true,
          ),
        )
        fields.push(
          @html.details([
            @html.summary("Studio placement · " + d.bundle + d.document),
            setup_field(
              "Bundle directory",
              d.bundle,
              v => send(Edit(Bundle(v))),
              path=true,
            ),
            setup_field(
              "Document path",
              d.document,
              v => send(Edit(Document(v))),
              path=true,
            ),
          ]),
        )
      }
      fields.push(
        setup_choice(
          "What does this repository provide?",
          [false, true],
          d.component_mode,
          b => if b { "A component" } else { "The whole product" },
          b => send(Edit(ComponentMode(b))),
        ),
      )
      if d.component_mode {
        if d.existing.bind(p => r.overview(p)) is Some(o) &&
          !o.components.is_empty() {
          fields.push(
            setup_choice(
              "Choose a Studio component",
              ["", ..o.components],
              d.component,
              v => if v.is_empty() { "Choose a component" } else { v },
              v => send(Edit(Component(v))),
            ),
          )
        }
        fields.push(
          setup_field("Component name", d.component, v => {
            send(Edit(Component(v)))
          }),
        )
      }
    }
    Confirm => {
      fields.push(
        @html.div(class="sample", [
          setup_line(
            Package,
            "Product",
            d.existing.map(p => p.label()).unwrap_or(d.product),
          ),
          setup_line(
            Branch,
            project.name,
            if d.component_mode {
              "Provides " + d.component
            } else {
              "Provides the whole product"
            },
          ),
        ]),
      )
      if d.existing is None &&
        r.creation is Some(review) &&
        review.preview
        is Available(
          markdown~,
          target_bundle~,
          target_path~,
          additional_files~,
          findings~,
        ) {
        fields.push(@html.h3("Files to create"))
        if review.index_text is Some(index) &&
          additional_files.get(0) is Some(file) {
          fields.push(
            @html.details(open=true, [@html.summary(file), @html.pre(index)]),
          )
        }
        fields.push(
          @html.details(open=true, [
            @html.summary(target_bundle + target_path),
            @html.pre(markdown),
          ]),
        )
        if review.document is Some(child) {
          fields.push(
            @html.details(open=true, [
              @html.summary(target_bundle + child.path),
              @html.pre(child.markdown),
            ]),
          )
        }
        for finding in findings {
          fields.push(@html.p(finding.message))
        }
      }
      fields.push(
        setup_button(
          "Edit",
          send(Phase(if d.existing is Some(_) { Configure } else { Create })),
        ),
      )
    }
    // Only the Account and the directory have these phases.
    Alone | Own | Disconnect(_) => ()
  }
  fields
}

///|
fn factory_bundle_status_text(state : @app.RepoFactoryBundleState) -> String {
  match state {
    NotInstalled => "Not installed"
    Healthy(summary) => "Healthy · " + summary
    Outdated(summary) => "Outdated · " + summary
    NeedsAttention(problems) =>
      "Needs attention · " + problems.iter().join("; ")
  }
}

///|
fn factory_fields(
  d : @state.SetupDraft,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  guard r.project is Some(_) && r.workspace is Some(_) else {
    return [setup_button("Choose a repository", send(Go(Repository)))]
  }
  let fields : Array[@html.Html] = []
  match d.phase {
    Saved => {
      if r.repo_setup is Some(rs) {
        fields.push(
          setup_line(
            Check,
            "Factory bundle",
            factory_bundle_status_text(rs.factory),
          ),
        )
        if !rs.agents.is_empty() {
          fields.push(
            setup_line(
              Layers,
              "Agents & profile",
              rs.agents.iter().map(a => a.label()).join(", ") +
              rs.profile.map(p => " · " + p.label()).unwrap_or(""),
            ),
          )
        }
        if !(rs.openspec is NotInstalled) {
          fields.push(
            setup_line(
              FileText,
              "OpenSpec schema",
              rs.openspec_schema.map(s => s.label() + " · ").unwrap_or("") +
              factory_bundle_status_text(rs.openspec),
            ),
          )
        }
        if !(rs.gitattributes is NotInstalled) {
          fields.push(
            setup_line(
              Check,
              ".gitattributes",
              factory_bundle_status_text(rs.gitattributes),
            ),
          )
        }
      }
      fields.push(
        setup_button("Continue to Product catalog", send(Go(Catalog))),
      )
      fields.push(setup_button("Adjust selection", send(Phase(Start))))
    }
    Confirm => {
      match r.factory_preview {
        None =>
          fields.push(
            @html.p(
              "Preview is unavailable. Return to choose agents and profile.",
            ),
          )
        Some(preview) =>
          if !preview.refusals.is_empty() {
            fields.push(@html.h3("Refusals"))
            for refusal in preview.refusals {
              fields.push(
                @html.p(attrs=@html.Attrs::build().role("alert"), refusal),
              )
            }
          } else {
            fields.push(
              @html.h3("Planned file changes (\{preview.changes.length()})"),
            )
            if preview.changes.is_empty() {
              fields.push(
                @html.p(
                  "All managed files and .gitattributes rules are already up to date.",
                ),
              )
            } else {
              let rows : Array[@html.Html] = []
              for change in preview.changes {
                let tag = match change.kind {
                  AddFile => "Create"
                  ReplaceFile => "Update"
                  RemoveFile => "Delete"
                }
                rows.push(
                  @html.li([@html.strong(tag + " "), @html.code(change.path)]),
                )
              }
              fields.push(@html.ul(rows))
            }
            for note in preview.notes {
              fields.push(@html.p(note))
            }
          }
      }
      fields.push(setup_button("Edit selection", send(Phase(Start))))
    }
    _ => {
      if r.repo_setup is Some(rs) && !(rs.factory is NotInstalled) {
        fields.push(
          setup_line(
            Layers,
            "Current repository status",
            factory_bundle_status_text(rs.factory),
          ),
        )
        if !(rs.gitattributes is NotInstalled) {
          fields.push(
            setup_line(
              FileText,
              ".gitattributes",
              factory_bundle_status_text(rs.gitattributes),
            ),
          )
        }
      }
      fields.push(@html.h3("Agent tools"))
      let agent_buttons : Array[@html.Html] = []
      for agent in @app.FactoryAgentId::all() {
        let checked = d.factory_agents.contains(agent)
        agent_buttons.push(
          @html.button(
            type_="button",
            class="mc-setup-toggle",
            attrs=@html.Attrs::build().aria_pressed(checked.to_string()),
            on_click=send(Edit(ToggleAgent(agent))),
            [
              if checked {
                @assets.decorative_icon(Check, size=Sm)
              } else {
                @assets.decorative_icon(Plus, size=Sm)
              },
              @html.text(agent.label()),
            ],
          ),
        )
      }
      fields.push(
        @html.div(
          attrs=@html.Attrs::build().role("group").aria_label("Agent tools"),
          agent_buttons,
        ),
      )
      fields.push(
        setup_choice(
          "Language profile",
          @app.FactoryProfileId::all().iter().to_array(),
          d.factory_profile,
          p => p.label(),
          p => send(Edit(FactoryProfile(p))),
        ),
      )
      let schema_options : Array[@app.OpenSpecSchemaId?] = [
        None,
        Some(MoonrockzDesign),
        Some(HtmlDesign),
      ]
      fields.push(
        setup_choice(
          "OpenSpec schema (optional)",
          schema_options,
          d.openspec_schema,
          s => s.map(v => v.label()).unwrap_or("None (skip OpenSpec schema)"),
          s => send(Edit(OpenSpecSchema(s))),
        ),
      )
      fields.push(
        @html.button(
          type_="button",
          class="mc-setup-toggle",
          attrs=@html.Attrs::build().aria_pressed(
            d.update_gitattributes.to_string(),
          ),
          on_click=send(Edit(UpdateGitattributes(!d.update_gitattributes))),
          [
            if d.update_gitattributes {
              @assets.decorative_icon(Check, size=Sm)
            } else {
              @assets.decorative_icon(Plus, size=Sm)
            },
            @html.text("Add LF line-ending rules to .gitattributes"),
          ],
        ),
      )
      if d.openspec_schema is Some(_) {
        fields.push(
          @html.button(
            type_="button",
            class="mc-setup-toggle",
            attrs=@html.Attrs::build().aria_pressed(
              d.run_openspec_init.to_string(),
            ),
            on_click=send(Edit(RunOpenSpecInit(!d.run_openspec_init))),
            [
              if d.run_openspec_init {
                @assets.decorative_icon(Check, size=Sm)
              } else {
                @assets.decorative_icon(Plus, size=Sm)
              },
              @html.text("Run openspec init when OpenSpec CLI is available"),
            ],
          ),
        )
      }
    }
  }
  fields
}
