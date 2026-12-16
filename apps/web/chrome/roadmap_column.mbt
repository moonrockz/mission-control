// The list column of the mode `Roadmap` in Products: each roadmap with its
// milestones in order, and then the milestones on no roadmap.

///|
fn products_mode_tabs(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let tabs = @state.ProductsMode::all()
    .iter()
    .map(mode => {
      let active = model.products_mode == mode
      @html.button(
        type_="button",
        class=if active {
          "mc-prod-mode-tab mc-prod-mode-tab-active"
        } else {
          "mc-prod-mode-tab"
        },
        attrs=@html.Attrs::build().role("tab").aria_selected(active.to_string()),
        on_click=emit(ActionChosen(SetProductsMode(mode))),
        mode.label(),
      )
    })
    .collect()
  @html.div(
    class="mc-prod-mode-tabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Products views"),
    tabs,
  )
}

///|
fn roadmap_row(
  active : Bool,
  title : String,
  meta : Array[@html.Html],
  on_click : @cmd.Cmd,
  mark~ : @html.Html = @html.nothing,
) -> @html.Html {
  let attrs = @html.Attrs::build()
  if active {
    attrs.aria_current("page") |> ignore
  }
  @rui.sidebar_menu_item(
    @rui.sidebar_menu_button(
      is_active=active,
      class=if active {
        "mc-row mc-tree-card mc-tree-active"
      } else {
        "mc-row mc-tree-card"
      },
      title~,
      attrs~,
      on_click~,
      style=[
        "height:auto;min-height:2rem;padding:0.45rem 0.55rem;align-items:flex-start;gap:0.5rem",
      ],
      [
        mark,
        @html.span(class="mc-list-lines", [
          @html.span(class="mc-cut mc-list-title", title),
          @html.span(class="mc-list-meta", meta),
        ]),
      ],
    ),
  )
}

///|
fn roadmap_list_column(
  model : Model,
  project : @app.Project,
  emit : @cmd.Emit[Msg],
  leave~ : (Msg) -> @cmd.Cmd,
) -> @html.Html {
  let query = model.roadmap.query.trim().to_owned().to_lower()
  let rows : Array[@html.Html] = []
  let say = (text : String) => {
    rows.push(@rui.sidebar_menu_item(@html.p(class="mc-list-note", text)))
  }
  match model.roadmap_content() {
    Waiting => say("Reading the plan…")
    NoPlanningData(reason) => say("The plan cannot be read: \{reason}")
    PlanReady(report, ..) => {
      let open_milestone = model
        .open_milestone(report)
        .map(item => item.document.name)
      let open_roadmap = model
        .open_roadmap(report)
        .map(item => item.document.name)
      let matches = (text : String) => {
        query.is_empty() || text.to_lower().contains(query)
      }
      let milestone_row = (
        milestone : @app.PlanningMilestone,
        roadmap : String?,
        number : Int32?,
      ) => {
        let name = milestone.document.name
        let status = milestone.status
        roadmap_row(
          open_milestone == Some(name) &&
          (roadmap is None || roadmap == open_roadmap),
          milestone.document.title,
          [
            @html.span(@state.milestone_status_text(status)),
            @html.span(
              match milestone.target {
                Some(target) => @state.plan_date_text(target)
                None => "No target"
              },
            ),
          ],
          leave(Roadmap(MilestoneOpened(name, roadmap~))),
          mark=match number {
            None => @html.nothing
            Some(number) =>
              @html.span(
                class="mc-rm-dot mc-rm-dot-small",
                attrs=@html.Attrs::build()
                  .aria_hidden("true")
                  .data_set("status", status.label()),
                if status is Reached {
                  @assets.decorative_icon(Check, size=Xs)
                } else {
                  @html.text(number.to_string())
                },
              )
          },
        )
      }
      let mut found = false
      for roadmap in report.roadmaps {
        let name = roadmap.document.name
        let is_open = open_roadmap == Some(name)
        let children : Array[@html.Html] = []
        // The milestones of a closed roadmap show only when the filter finds one.
        if is_open || !query.is_empty() {
          for index, entry in roadmap.entries {
            if report.milestone_of(entry.milestone) is Some(milestone) &&
              matches(milestone.document.title) {
              children.push(
                milestone_row(milestone, Some(name), Some(index + 1)),
              )
            }
          }
        }
        guard matches(roadmap.document.title) || !children.is_empty() else {
          continue
        }
        found = true
        rows.push(
          roadmap_row(
            is_open && open_milestone is None,
            roadmap.document.title,
            [
              @html.span(
                @ui.count_text(
                  roadmap.entries.length(),
                  "milestone",
                  "milestones",
                ),
              ),
            ],
            leave(Roadmap(RoadmapOpened(name))),
          ),
        )
        rows.append(children)
      }
      let others = report.milestones.filter(item => {
        item.roadmaps.is_empty() && matches(item.document.title)
      })
      if !others.is_empty() {
        found = true
        say("On no roadmap")
        for milestone in others {
          rows.push(milestone_row(milestone, None, None))
        }
      }
      if !found {
        say(
          if query.is_empty() {
            "No milestones in \{project.title}."
          } else {
            "No milestone has this text."
          },
        )
      }
    }
  }
  @rui.sidebar_group([
    @rui.sidebar_group_label(
      @html.span(class="mc-cut", "Roadmap · \{project.title}"),
    ),
    @rui.sidebar_group_content(
      @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
        @html.div(class="mc-prod-sidebar-controls", [
          products_mode_tabs(model, emit),
          @html.div(class="mc-prod-search-wrap", [
            @html.span(
              class="mc-prod-search-icon",
              @assets.decorative_icon(Search, size=Sm),
            ),
            @html.input(
              id="mc-roadmap-search",
              class="mc-prod-search-input",
              input_type=Search,
              value=model.roadmap.query,
              placeholder="Filter milestones…",
              attrs=@html.Attrs::build().aria_label("Filter milestones"),
              on_input=text => emit(Roadmap(FilterTyped(text))),
            ),
          ]),
        ]),
        @rui.sidebar_menu(style=["gap:0.25rem"], rows),
      ]),
    ),
  ])
}
