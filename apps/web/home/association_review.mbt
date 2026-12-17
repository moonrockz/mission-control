///|
fn association_summary(
  model : Model,
  r : @app.SetupReport,
  project : @app.Project,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let s = model.setup
  let a = s.draft.association
  let saved = a.page is SavedLinks
  let result = r.resolve_products(a.links)
  let fields = [
    @html.div(class="mc-assoc-row", [
      @assets.decorative_icon(Folder),
      @html.b(project.name),
      if saved {
        if r.project_complete() {
          @html.span(class="mc-assoc-good", "Complete")
        } else {
          @html.span(class="mc-assoc-tag", "Product required")
        }
      } else {
        @html.nothing
      },
    ]),
    @html.h2([
      @html.text("Direct links "),
      @html.span(class="mc-assoc-tag", a.links.length().to_string()),
    ]),
  ]
  for link in a.links {
    let node = r.associations.node(link)
    let item = node.map(n => n.item).unwrap_or(link)
    let kind = node.map(n => n.kind.label()).unwrap_or("Unresolved")
    let legacy = r
      .links()
      .filter(l => l.product.same_product(item) && l.component is Some(_))
    fields.push(
      @html.div(class="mc-assoc-connection", [
        if node is Some(n) {
          association_badge(n.kind)
        } else {
          @assets.decorative_icon(Warning)
        },
        @html.div(
          class="mc-assoc-detail",
          [
            @html.strong(item.name),
            @html.small(kind + " · " + association_source(item)),
            ..legacy
            .iter()
            .map(l => {
              @html.small(
                "Legacy Component label · " + l.component.unwrap_or(""),
              )
            })
            .to_array(),
            if saved {
              @ui.linked_projects(r, item, model.projects.unwrap_or([]))
            } else {
              @html.nothing
            },
          ],
        ),
        if saved && node is Some(_) && item.source is Some(source) {
          setup_button("Open in Studio", send(Studio(source)))
        } else {
          @html.span(class="mc-assoc-tag", "Direct")
        },
      ]),
    )
  }
  if !saved {
    for previous in r.links() {
      if !a.contains(previous.product) {
        fields.push(
          @html.p(
            class="mc-assoc-warning",
            "Remove link · " + previous.product.label(),
          ),
        )
      }
    }
  }
  fields.push(
    @html.h2([
      @html.text("Associated Products "),
      @html.span(class="mc-assoc-tag", result.products.length().to_string()),
    ]),
  )
  // Keep equal titles distinguishable even when source details are closed.
  let counts : Map[String, Int32] = Map([])
  for node in r.associations.nodes {
    let name = node.item.name
    counts[name] = counts.get(name).unwrap_or(0) + 1
  }
  let display = (p : @app.SetupProduct) => {
    if counts.get(p.name).unwrap_or(0) > 1 {
      p.label()
    } else {
      p.name
    }
  }
  for item in result.products {
    let paths = result.paths.filter(path => {
      path.problem is None &&
      path.items.last() is Some(leaf) &&
      leaf.same_product(item)
    })
    fields.push(
      @html.div(class="mc-assoc-connection", [
        association_badge(Product),
        @html.div(
          class="mc-assoc-detail",
          [
            @html.strong(display(item)),
            ..paths
            .iter()
            .map(path => {
              let last = path.items.length() - 1
              let caption = if last == 0 {
                "Direct"
              } else {
                let kind = r.associations
                  .node(path.items[0])
                  .map(n => n.kind.label())
                  .unwrap_or("Link")
                let names : Array[String] = []
                for i in 0..<last {
                  names.push(display(path.items[i]))
                }
                "Via " + kind + " · " + names.join(" → ")
              }
              @html.details(class="mc-assoc-path", [
                @html.summary(
                  attrs=@html.Attrs::build().aria_label(
                    caption + " · " + display(item),
                  ),
                  caption,
                ),
                @html.small(path.label()),
              ])
            })
            .to_array(),
          ],
        ),
        @html.span(
          class=if a.contains(item) { "mc-assoc-tag" } else { "mc-assoc-good" },
          if a.contains(item) {
            "Direct"
          } else {
            "Inherited"
          },
        ),
      ]),
    )
  }
  for path in result.paths {
    if path.problem is Some(_) {
      fields.push(@html.p(class="mc-assoc-warning", path.label()))
    }
  }
  if result.products.is_empty() {
    fields.push(
      @html.p(
        class="mc-assoc-warning",
        "Project setup remains incomplete without a resolved Product.",
      ),
    )
  }
  if !saved {
    fields.push(
      @html.p(
        "Only direct links are saved. Inherited Products follow the catalog.",
      ),
    )
  }
  fields.push(
    @html.div(class="mc-assoc-footer", [
      setup_button(
        if saved {
          "Edit links"
        } else {
          "Add another link"
        },
        send(Association(EditLinks)),
      ),
      if !saved {
        setup_button("Cancel", send(Association(Discard)))
      } else {
        @html.nothing
      },
      @rui.button(
        type_="button",
        class="primary push",
        disabled=s.pending || (!saved && s.problem is Some(_)),
        on_click=send(
          if saved {
            Go(ReviewSetup)
          } else {
            Association(SaveLinks)
          },
        ),
        [
          @html.text(if saved { "Done" } else { "Save links" }),
          @assets.decorative_icon(Check, size=Sm),
        ],
      ),
    ]),
  )
  fields
}
