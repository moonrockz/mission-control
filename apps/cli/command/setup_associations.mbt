///|
/// Match Studio sources by workspace, bundle and document, even after a rename.
fn contains_source(
  items : ReadOnlyArray[@app.SetupProduct],
  candidate : @app.SetupProduct,
) -> Bool {
  items.iter().any(p => p.same_product(candidate))
}

///|
fn saved_selection(
  report : @app.SetupReport,
) -> ReadOnlyArray[@app.SetupProduct] {
  let items : Array[@app.SetupProduct] = []
  for link in report.links() {
    if !items.iter().any(p => p.same_product(link.product)) {
      items.push(link.product)
    }
  }
  ReadOnlyArray::from_array(items)
}

///|
fn source_label(report : @app.SetupReport, item : @app.SetupProduct) -> String {
  if item.source is None {
    return "Instance Product · " + item.label()
  }
  match report.associations.node(item) {
    Some(node) => node.kind.label() + " · " + node.item.label()
    None => "Unresolved · " + item.label()
  }
}

///|
/// Review and saved status use the same projection. A legacy Component
/// label describes the saved link and never selects a Studio document.
fn association_summary(
  report : @app.SetupReport,
  selected : ReadOnlyArray[@app.SetupProduct],
) -> String {
  let resolved = report.resolve_products(selected)
  let lines = ["Direct links · \{selected.length()}"]
  for item in selected {
    lines.push("  " + source_label(report, item))
    for link in report.links() {
      if link.product.same_product(item) && link.component is Some(label) {
        lines.push("    Legacy label · " + item.name + " includes " + label)
      }
    }
  }
  lines.push("Products · \{resolved.products.length()}")
  for product in resolved.products {
    lines.push("  " + product.label())
  }
  for path in resolved.paths {
    lines.push(
      (if path.problem is Some(_) { "Unresolved · " } else { "Path · " }) +
      path.label(),
    )
  }
  lines.join("\n")
}

///|
/// An explicit choice can be removed even when its document has disappeared.
fn association_choices(
  report : @app.SetupReport,
  selected : ReadOnlyArray[@app.SetupProduct],
  kind : @app.ProductResourceKind?,
  query : String,
) -> Array[@app.SetupProduct] {
  let choices = report.associations.nodes.iter().map(n => n.item).to_array()
  for item in [..saved_selection(report), ..selected] {
    if !choices.iter().any(p => p.same_product(item)) {
      choices.push(item)
    }
  }
  choices.filter(item => {
    (kind is None || report.associations.node(item).map(n => n.kind) == kind) &&
    source_label(report, item).to_lower().contains(query)
  })
}

///|
async fn SetupSession::review_associations(
  self : SetupSession,
  selected : ReadOnlyArray[@app.SetupProduct],
) -> Bool raise LaunchFailure {
  let report = self.report
  guard report.project is Some(project) &&
    report.review_links(selected) is Some(review) else {
    raise Refused(
      "Check the repository and refresh the catalog before reviewing links.",
    )
  }
  let lines = [
    "Review links · " + project.name + " · " + project.id.to_string(),
  ]
  for item in saved_selection(report) {
    if !contains_source(selected, item) {
      lines.push("Remove · " + source_label(report, item))
    }
  }
  lines.push(association_summary(report, selected))
  if report.resolve_products(selected).products.is_empty() {
    lines.push(
      "Project setup will remain incomplete without an active Product.",
    )
  }
  (self.host.write)(Stdout(lines.join("\n")))
  guard self.ask("Save these direct links in Config DB? [y/N]").to_lower() ==
    "y" else {
    return false
  }
  self.save(ConfirmLinks(review))
  (self.host.write)(
    Stdout(
      "Saved in Config DB\n" +
      association_summary(self.report, saved_selection(self.report)),
    ),
  )
  true
}

///|
async fn SetupSession::inspect_association(
  self : SetupSession,
  item : @app.SetupProduct,
) -> Unit noraise {
  for link in self.report.data.records {
    if link.relation is Some(Owns(p)) && p.same_product(item) {
      (self.host.write)(Stdout(link.summary()))
    }
  }
  if self.report.overview(item) is Some(o) {
    (self.host.write)(
      Stdout(
        o.description +
        "\nOwner · " +
        o.owner.unwrap_or("Unassigned") +
        "\nComponents · " +
        o.components.iter().join(", "),
      ),
    )
  }
}

///|
/// Keep a single draft across filters and confirmation refusals. Refresh
/// reads current facts only on request. It never confirms or calls Assist.
async fn SetupSession::product(
  self : SetupSession,
  suggestions~ : ReadOnlyArray[@app.SetupProduct] = [],
) -> Unit raise LaunchFailure {
  guard self.report.project is Some(project) &&
    self.report.workspace is Some(ws) else {
    (self.host.write)(
      Stdout("Choose a repository first. You can finish setup later."),
    )
    return
  }
  let mut selected = saved_selection(self.report)
  for item in suggestions {
    if !contains_source(selected, item) {
      selected = ReadOnlyArray::from_array([..selected, item])
    }
  }
  let mut query = ""
  let mut kind : @app.ProductResourceKind? = None
  let mut review = !suggestions.is_empty()
  let kinds : Array[@app.ProductResourceKind] = [Product, Suite, Component]
  while !self.ended {
    if self.report.project.map(p => p.id) != Some(project.id) ||
      self.report.workspace.map(w => w.id) != Some(ws.id) {
      raise Refused("The checkout changed. Reopen Product association.")
    }
    try {
      if review {
        review = false
        if self.review_associations(selected) {
          return
        }
      }
      let choices = association_choices(self.report, selected, kind, query)
      let labels = [
        "Review links", "Create Product", "Create Product Suite", "Create Component",
        "Search", "Filter by kind", "Refresh catalog",
      ]
      let offset = labels.length()
      for item in choices {
        labels.push(
          (if contains_source(selected, item) { "[x] " } else { "[ ] " }) +
          source_label(self.report, item),
        )
      }
      (self.host.write)(
        Stdout(
          "Product association · " +
          project.name +
          " · " +
          ws.path +
          "\n" +
          association_summary(self.report, selected),
        ),
      )
      if choices.is_empty() {
        (self.host.write)(
          Stdout(
            "No matching sources. Change the search or create a Studio document.",
          ),
        )
      }
      let filter = kind.map(k => k.label()).unwrap_or("All") +
        (if query.is_empty() { "" } else { " · " + query })
      match
        self.choose(
          "Toggle a direct link · " + filter,
          labels,
          enter="cancel the draft",
        ) {
        None => return
        Some(0) => review = true
        Some(i) if i <= 3 => {
          let create = kinds[i - 1]
          let name = self.ask(create.label() + " name (Enter to cancel)")
          if !name.is_empty() &&
            self.create_source(create, name, None) is Some(item) &&
            !contains_source(selected, item) {
            selected = ReadOnlyArray::from_array([..selected, item])
          }
        }
        Some(4) =>
          query = self.ask("Name or source (Enter to clear)").to_lower()
        Some(5) =>
          if self.choose(
              "Filter by kind",
              ["All", ..kinds.map(k => k.label())],
              enter="go back",
            )
            is Some(i) {
            kind = if i == 0 { None } else { Some(kinds[i - 1]) }
          }
        Some(6) => {
          self.save(Status)
          selected = selected.map(p => {
            self.report.associations.node(p).map(n => n.item).unwrap_or(p)
          })
          (self.host.write)(
            Stdout(
              "Current saved links\n" +
              association_summary(self.report, saved_selection(self.report)),
            ),
          )
        }
        Some(i) => {
          let item = choices[i - offset]
          if contains_source(selected, item) {
            selected = selected.filter(p => !p.same_product(item))
          } else {
            self.inspect_association(item)
            selected = ReadOnlyArray::from_array([..selected, item])
          }
        }
      }
    } catch {
      Refused(reason) =>
        (self.host.write)(
          Stdout(
            reason +
            "\nYour draft is still open. Refresh the catalog and review the links again.",
          ),
        )
      err => raise err
    }
  }
}
