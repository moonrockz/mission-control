///|
fn association_badge(kind : @app.ProductResourceKind) -> @html.Html {
  let (icon, style) : (@assets.Icon, String) = match kind {
    Suite => (Layers, "suite")
    Product => (Package, "product")
    Component => (LayoutGrid, "component")
  }
  @html.span(class="mc-assoc-badge " + style, @assets.decorative_icon(icon))
}

///|
fn association_source(item : @app.SetupProduct) -> String {
  match item.source {
    None => "Local record"
    Some(source) if source.bundle.is_empty() =>
      "Restore access or remove this link."
    Some(source) =>
      source.target.project.short_id() +
      "/" +
      source.target.workspace.short_id() +
      " · " +
      source.bundle +
      source.document
  }
}

///|
fn product_count(count : Int32) -> String {
  if count == 1 {
    "1 Product"
  } else {
    "\{count} Products"
  }
}

///|
fn association_picker(
  s : @state.Setup,
  r : @app.SetupReport,
  project : @app.Project,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let d = s.draft
  let a = d.association
  let resolved = r.resolve_products(a.links)
  let choose = event => send(Association(event))
  let kinds : Array[@app.ProductResourceKind] = [Suite, Product, Component]
  let search = "Search " + a.kind.label() + "s"
  let fields = [
    @html.p([
      @html.text("Which Products does "),
      @html.b(project.name),
      @html.text(" contribute to?"),
    ]),
    @html.div(
      class="mc-assoc-types",
      attrs=@html.Attrs::build().role("group").aria_label("Association type"),
      kinds.map(kind => {
        @html.button(
          type_="button",
          attrs=@html.Attrs::build().aria_pressed((kind == a.kind).to_string()),
          on_click=choose(Filter(kind)),
          [association_badge(kind), @html.text(kind.label())],
        )
      }),
    ),
    @html.div(class="mc-assoc-row mc-assoc-tools", [
      @html.label(class="mc-assoc-search", [
        @assets.decorative_icon(Search),
        @html.input(
          value=d.search,
          placeholder=search + "…",
          attrs=@html.Attrs::build().aria_label(search),
          on_input=@cmd.Emit(v => send(Edit(Search(v)))),
        ),
      ]),
      @html.button(
        type_="button",
        class="plain",
        disabled=s.pending || !r.associations.writable,
        on_click=choose(StartCreation),
        [
          @assets.decorative_icon(Plus, size=Sm),
          @html.text(
            match a.kind {
              Suite => "Create suite"
              Product => "Create product"
              Component => "Create component"
            },
          ),
        ],
      ),
    ]),
  ]
  if !r.associations.writable {
    fields.push(
      @html.p("Creating Studio files requires write access to this checkout."),
    )
  }
  let shown : Array[@app.SetupProduct] = []
  for node in r.associations.nodes {
    let item = node.item
    guard node.kind == a.kind &&
      @state.finds(d.search.trim().to_owned(), item.label(), []) else {
      continue
    }
    shown.push(item)
    let selected = a.contains(item)
    let from = r.resolve_products([item])
    let caption = match node.kind {
      Product => "Product"
      Suite => "Product Suite · " + product_count(from.products.length())
      Component =>
        node.targets
        .get(0)
        .map(p => "Component of " + p.name)
        .unwrap_or("No associated Product")
    }
    let branches : Array[@html.Html] = []
    if selected {
      let seen : Array[@app.SetupProduct] = []
      for path in from.paths {
        guard path.problem is None else { continue }
        for index, part in path.items {
          if index > 0 &&
            !seen.iter().any(p => p.same_product(part)) &&
            r.associations.node(part) is Some(child) {
            seen.push(part)
            branches.push(
              @html.div(class="mc-assoc-branch", [
                association_badge(child.kind),
                @html.span(part.name),
                @html.small(class="push", child.kind.label()),
              ]),
            )
          }
        }
      }
    }
    fields.push(
      @html.div(class="mc-assoc-choice", [
        @html.button(
          type_="button",
          class="mc-assoc-item",
          attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
          on_click=choose(Toggle(item)),
          [
            association_badge(node.kind),
            @html.span([
              @html.strong(item.name),
              @html.small(caption + " · " + association_source(item)),
            ]),
            @html.span(
              class="mc-assoc-mark push",
              if selected {
                @assets.decorative_icon(Check, size=Sm)
              } else {
                @html.nothing
              },
            ),
          ],
        ),
        if branches.is_empty() {
          @html.nothing
        } else {
          @html.div(class="mc-assoc-tree", branches)
        },
      ]),
    )
  }
  if shown.is_empty() {
    fields.push(@html.p(class="mc-assoc-empty", "No matches"))
  }
  let other = a.links.filter(p => !shown.iter().any(v => v.same_product(p)))
  if !other.is_empty() {
    fields.push(
      @html.div(
        class="mc-assoc-row",
        [
          @html.small("Also selected"),
          ..other
          .iter()
          .map(p => {
            @html.button(
              type_="button",
              class="plain",
              attrs=@html.Attrs::build().aria_label("Remove " + p.label()),
              on_click=choose(Toggle(p)),
              [@html.text(p.label()), @assets.decorative_icon(Close, size=Sm)],
            )
          })
          .to_array(),
        ],
      ),
    )
  }
  for path in resolved.paths {
    if path.problem is Some(_) {
      fields.push(@html.p(class="mc-assoc-warning", path.label()))
    }
  }
  if !a.links.is_empty() && a.kind is Suite {
    fields.push(@html.p("Product links follow Suite membership automatically."))
  }
  fields.push(
    @html.div(class="mc-assoc-footer", [
      setup_button("Finish later", send(Close)),
      if s.edits.iter().any(entry => entry.0 is Catalog) ||
        s.staged.iter().any(row => @state.advice_step(row) is Catalog) {
        setup_button("Discard draft", choose(Discard))
      } else {
        @html.nothing
      },
      @html.small(
        class="push",
        attrs=@html.Attrs::build().role("status"),
        product_count(resolved.products.length()),
      ),
      @rui.button(
        type_="button",
        class="primary",
        disabled=s.pending ||
          r.workspace is None ||
          (a.links.is_empty() && r.links().is_empty()),
        on_click=choose(ReviewSelection),
        [
          @html.text("Review links"),
          @assets.decorative_icon(ChevronRight, size=Sm),
        ],
      ),
    ]),
  )
  fields
}
