///|
/// People uses the same reviewed directory edits as setup. It works before a
/// project exists and does not open the personal Account checklist.
pub fn people_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  let content = match s.report {
    None =>
      @html.div([
        @html.h1(
          id=@state.main_title_id,
          attrs=@html.Attrs::build().tabindex(-1),
          "People",
        ),
        if s.problem is Some(problem) {
          @html.div([
            @html.p(attrs=@html.Attrs::build().role("alert"), problem),
            setup_button("Reload directory", send(Save(Status, None))),
          ])
        } else {
          @html.p("Loading the directory…")
        },
      ])
    Some(report) if s.screen is Some(People) => people_editor(s, report, send)
    Some(report) => people_list(model, report.data, emit)
  }
  @html.div(class="mc-today mc-people", [@html.div(class="mc-setup", content)])
}

///|
fn people_editor(
  s : @state.Setup,
  report : @app.SetupReport,
  send : (SetupEvent) -> @cmd.Cmd,
) -> @html.Html {
  let d = s.draft
  let (title, description, submit) = setup_caption(
    People,
    d,
    report,
    "",
    "",
    "",
  )
  let back = send(Browse(s.people))
  let actions = [
    setup_button(if d.phase is Saved { "Done" } else { "Cancel" }, back),
  ]
  if submit != "" {
    if d.phase is Configure || d.phase is Confirm {
      actions.push(
        setup_button(
          "Back",
          send(Phase(setup_back(People, d).unwrap_or(Start))),
        ),
      )
    }
    actions.push(
      @rui.button(type_="submit", class="primary", disabled=s.pending, submit),
    )
  }
  @html.form(
    class="section mc-people-editor",
    on_submit=if submit == "" || s.pending {
      @cmd.none
    } else {
      send(Submit(People, None))
    },
    [
      setup_button("Back to " + s.people.label(), back),
      @html.h1(
        id="mc-setup-heading",
        attrs=@html.Attrs::build().tabindex(-1),
        title,
      ),
      @html.p(description),
      ..directory_fields(People, d, report, send, standalone=true),
      if s.problem is Some(text) {
        @html.div([
          @html.p(attrs=@html.Attrs::build().role("alert"), text),
          setup_button("Discard changes and reload", send(Save(Status, None))),
        ])
      } else {
        @html.nothing
      },
      @html.div(class="actions", actions),
    ],
  )
}

///|
fn people_list(
  model : Model,
  data : @app.SetupData,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  let rows : Array[@html.Html] = []
  let section = s.people
  let query = s.draft.search
  let (hint, action) : (String, @html.Html) = match section {
    Directory =>
      (
        "Find a colleague, their teams and the roles they hold.",
        @html.button(
          type_="button",
          class="primary",
          on_click=send(New(Individual)),
          "Add a person",
        ),
      )
    Teams =>
      (
        "See team members, leads and product ownership.",
        @html.button(
          type_="button",
          class="primary",
          on_click=send(New(Team)),
          "Create a team",
        ),
      )
    Organization =>
      (
        "Connect teams, departments and other groups.",
        @html.details(
          [
            @html.summary("Create a group"),
            ..@app.PartyKind::all()
            .iter()
            .filter(kind => !(kind is Individual || kind is Team))
            .map(kind => setup_button("Create " + kind.label(), send(New(kind))))
            .collect(),
          ],
        ),
      )
    Roles =>
      (
        "Choose a person to assign a role in a group. Roles here grant no permissions.",
        setup_button("Choose a person", send(Browse(Directory))),
      )
    Responsibilities =>
      (
        "Product ownership is shared across projects. Review requests follow the Home scope.",
        setup_button(
          "Open My reviews",
          emit(ActionChosen(SetHomeView(MyReviews))),
        ),
      )
  }
  match section {
    Roles =>
      for role in @app.LeadershipRole::all() {
        let holders : Array[@html.Html] = []
        for link in data.records {
          guard link.relation is Some(Holds(position)) && position.role == role else {
            continue
          }
          let detail = position.group.label() +
            " · " +
            position.group.kind.label()
          if @state.finds(query, link.party.label(), [role.label(), detail]) {
            holders.push(people_row(link.party, detail, send))
          }
        }
        if query.is_empty() ||
          !holders.is_empty() ||
          @state.finds(query, role.label(), []) {
          rows.push(@html.h2(role.label()))
          if holders.is_empty() {
            rows.push(@html.p("No assignments."))
          } else {
            rows.append(holders)
          }
        }
      }
    Responsibilities =>
      for link in data.records {
        guard link.relation is Some(Owns(product)) else { continue }
        if @state.finds(query, link.party.label(), [
            product.label(),
            link.party.kind.label(),
          ]) {
          rows.push(people_row(link.party, "Owns " + product.label(), send))
        }
      }
    Directory | Teams | Organization =>
      for party in data.parties() {
        match (section, party.kind) {
          (Directory, Individual) | (Teams, Team) => ()
          (Organization, Individual | Team) => continue
          (Organization, _) => ()
          _ => continue
        }
        let facts : Array[String] = []
        if data.account is Some(a) && a.person == Some(party) {
          for identity in a.identities {
            facts.push("GitHub @" + identity.login)
          }
        }
        for link in data.records {
          match link.relation {
            Some(Holds(position)) if link.party == party =>
              facts.push(
                position.role.label() + " in " + position.group.label(),
              )
            Some(Holds(position)) if position.group == party =>
              facts.push(position.role.label() + " · " + link.party.label())
            Some(MemberOf(team)) if team == party =>
              facts.push("Member · " + link.party.label())
            Some(MemberOf(team)) if link.party == party =>
              facts.push("Member of " + team.label())
            Some(PartOf(group)) if group == party =>
              facts.push(link.party.label())
            Some(PartOf(group)) if link.party == party =>
              facts.push("Part of " + group.label())
            Some(Owns(product)) if link.party == party =>
              facts.push("Owns " + product.label())
            _ => ()
          }
        }
        if @state.finds(query, party.label(), [party.kind.label(), ..facts]) {
          rows.push(people_row(party, facts.join("  /  "), send))
        }
      }
  }
  @html.div(class="section mc-people-list", [
    @html.div(class="head", [
      @html.div([
        @html.h1(
          id=@state.main_title_id,
          attrs=@html.Attrs::build().tabindex(-1),
          section.label(),
        ),
        @html.p(hint),
      ]),
      if model.demo_project() is Some(_) {
        @html.span(class="key", "Sample directory")
      } else {
        action
      },
    ]),
    if section is Responsibilities {
      @html.h2("Product owners")
    } else {
      @html.nothing
    },
    setup_field(
      if section is Responsibilities {
        "Search product owners"
      } else {
        "Search the directory"
      },
      query,
      text => send(Edit(Search(text))),
      optional=true,
    ),
    if rows.is_empty() {
      @html.p(
        class="mc-people-empty",
        if !query.is_empty() {
          "No matches. Try a different name."
        } else {
          match section {
            Directory =>
              "Add a person to start the directory. This creates no login or invitation."
            Teams => "Create a team, then choose its members."
            Organization => "Create a group to start connecting teams."
            Roles => "No roles assigned."
            Responsibilities =>
              "No product owners yet. Open a person or team to edit ownership."
          }
        },
      )
    } else {
      @html.div(class="mc-people-rows", rows)
    },
    if section is Responsibilities {
      review_responsibilities(model.home_reviews())
    } else {
      @html.nothing
    },
  ])
}

///|
fn people_row(
  party : @app.Party,
  detail : String,
  send : (SetupEvent) -> @cmd.Cmd,
) -> @html.Html {
  @html.button(
    type_="button",
    class="mc-people-row",
    on_click=send(ViewRecord(party)),
    [
      @html.span(
        class="mc-setup-avatar",
        if party.kind is Individual {
          @html.text(@state.profile_initials(party.name))
        } else {
          @assets.decorative_icon(
            if party.kind is Team {
              Users
            } else {
              Layers
            },
          )
        },
      ),
      @html.span([@html.b(party.label()), @html.small(party.kind.label())]),
      @html.span(class="muted", detail),
      @assets.decorative_icon(ChevronRight),
    ],
  )
}

///|
fn review_responsibilities(facts : @state.HomeReviewsFacts) -> @html.Html {
  let rows = [@html.h2("Review requests")]
  if facts.waiting {
    rows.push(@html.p("Loading reviews…"))
  }
  if !facts.failures.is_empty() || !facts.problems.is_empty() {
    rows.push(
      @html.p("Some reviews are unavailable. Open My reviews for details."),
    )
  } else if !facts.waiting &&
    facts.requests.is_empty() &&
    facts.recent_notices.is_empty() {
    rows.push(@html.p("No review requests in the current Home scope."))
  }
  for entry in facts.requests {
    let r = entry.request
    rows.push(
      setup_line(
        FileText,
        r.artifact_title,
        entry.project.name +
        " · " +
        r.raci_role.label() +
        " · " +
        r.assignment_source,
      ),
    )
    rows.push(
      @html.p(
        (if r.can_respond { "" } else { "Read only · " }) +
        r.authority_statement,
      ),
    )
    for decision in r.decisions {
      if decision.delegation_id is Some(_) {
        rows.push(
          @html.p(
            "Delegated decision · " +
            decision.actor_display_name +
            " on behalf of " +
            decision.represented_principal +
            " · " +
            decision.artifact_revision,
          ),
        )
      }
    }
  }
  for entry in facts.recent_notices {
    rows.push(
      setup_line(
        FileText,
        entry.notice.artifact_title,
        "Informed · " + entry.project.name,
      ),
    )
  }
  @html.div(rows)
}
