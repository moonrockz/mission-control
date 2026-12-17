///|
/// Route a reviewed row to the matching editor in either client.
pub fn SetupAdvice::step(self : SetupAdvice) -> String {
  match self.choice {
    Link(_, _) | DraftProduct(_, _) => "product"
    Owner(_, _) => "people"
    DefaultPersona(_) => "persona"
    Repository(_) => "repository"
    VerifiedProfile(_) => "profile"
    Teams(_) => "teams"
    Factory(_) => "factory"
  }
}

///|
/// Compact review labels. The citation always stays with the original row.
pub fn SetupAdvice::title(self : SetupAdvice) -> String {
  match self.choice {
    Link(_, _) => "Link this Studio document"
    DraftProduct(_, _) => "Create a product"
    Owner(_, name) => "What does “" + name + "” refer to?"
    DefaultPersona(_) => "Default persona"
    Repository(_) => "Repository"
    VerifiedProfile(_) => "My profile"
    Teams(_) => "My teams"
    Factory(_) => "Skills & factory"
  }
}

///|
/// A label is a lookup hint only. Keep distinct directory identifiers visible.
pub fn SetupAdvice::matching_parties(
  self : SetupAdvice,
  report : SetupReport,
) -> Array[Party] {
  guard self.choice is Owner(kind, name) else { return [] }
  let key = name.trim().to_owned().to_lower()
  report.data
  .parties()
  .filter(p => {
    (kind is None || kind == Some(p.kind)) &&
    (
      p.name.to_lower() == key ||
      p.identifier.map(id => id.to_lower()) == Some(key)
    )
  })
}

///|
fn scope_preview(component : String?) -> String {
  component.map(c => "Component · " + c).unwrap_or("Whole product")
}

///|
/// Explain the effect of each draft input and the remaining confirmation.
pub fn SetupAdvice::preview(self : SetupAdvice, report : SetupReport) -> String {
  match self.choice {
    Link(product, component) => {
      let scope = if report.associations.node(product) is Some(node) {
        let paths = report.resolve_products([product]).paths
        node.kind.label() +
        " · " +
        paths.iter().map(path => path.label()).join(" · ")
      } else {
        scope_preview(component)
      }
      "Link to " +
      product.name +
      " (" +
      self.evidence +
      ") · " +
      scope +
      ". Reuse the Studio document. Save updates the Config DB only."
    }
    DraftProduct(name, component) =>
      name +
      " · " +
      scope_preview(component) +
      ". Review Studio files and their location before writing to the checkout and linking in the Config DB."
    Owner(None, _) => "Owner type left open. You can return to this later."
    Owner(Some(kind), name) => {
      let matches = self.matching_parties(report)
      let action = if matches.is_empty() {
        "Review a new Config DB record separately."
      } else {
        "Check existing records · " + matches.map(p => p.label()).join(", ")
      }
      "Look up " +
      name +
      " as " +
      kind.label() +
      ". " +
      action +
      " No ownership or membership change."
    }
    DefaultPersona(key) => {
      let label = setup_personas()
        .iter()
        .find_first(p => p.0 == key)
        .map(p => p.1)
        .unwrap_or(key)
      "Preview Today as " +
      label +
      ". Save updates your Config DB preference only."
    }
    Repository(path) =>
      "Review the local folder " +
      path +
      ". Registration uses the Config DB. No checkout files change."
    VerifiedProfile(identity) =>
      "Review @" +
      identity.login +
      " in Account. Only you can verify an identity."
    Teams(team) =>
      "Review " +
      team.label() +
      " in My teams. Confirm any Config DB relationship separately."
    Factory(agent) =>
      "Review " +
      agent.label() +
      " in Skills & factory. Preview checkout files before installing."
  }
}

///|
/// Check edited values and their original targets before opening the editor.
pub fn SetupAdvice::problem(
  self : SetupAdvice,
  report : SetupReport,
) -> String? {
  let stale = Some("Setup changed. Check the sources again.")
  match self.choice {
    Link(_, Some(c)) | DraftProduct(_, Some(c)) if setup_input_problem(c) =>
      Some("Enter a component name of 1 to 80 characters.")
    Link(_, Some(_)) if !report.associations.nodes.is_empty() =>
      Some("Choose the Component document in Product association.")
    Link(p, _) =>
      if !report.catalog.contains(p) ||
        report.assist_document(p) is None ||
        report.links().iter().any(link => link.product.same_product(p)) {
        stale
      } else {
        None
      }
    DraftProduct(name, _) =>
      if report.notice is Some(_) ||
        !report.associations.writable ||
        report.workspace is None ||
        report.project is None {
        stale
      } else if report.product_name_taken(name) {
        Some(
          "This product is already in the catalog. Review the existing product.",
        )
      } else if setup_input_problem(name) {
        Some("Enter a product name of 1 to 80 characters.")
      } else {
        None
      }
    Owner(Some(Team | Organization), name) =>
      if setup_input_problem(name) {
        Some("Enter a name of 1 to 80 characters.")
      } else {
        None
      }
    Owner(_, _) => Some("Choose Team or Organization, or leave this for later.")
    DefaultPersona(key) =>
      if report.data.persona is Some(_) ||
        !setup_personas().iter().any(p => p.0 == key) {
        stale
      } else {
        None
      }
    Repository(path) =>
      if path.trim().is_empty() || path.iter().any(is_control_char) {
        Some("Enter a local folder.")
      } else {
        None
      }
    VerifiedProfile(identity) =>
      if report.data.account is Some(a) && a.identities.contains(identity) {
        None
      } else {
        stale
      }
    Teams(team) =>
      if team.kind is Team &&
        report.data.person() is Some(person) &&
        report.data.has_party(team) &&
        !report.data.records.contains({
          party: person,
          relation: Some(MemberOf(team)),
        }) {
        None
      } else {
        stale
      }
    Factory(_) =>
      if report.repo_setup is Some({ factory: NotInstalled, agents, .. }) &&
        agents.is_empty() {
        None
      } else {
        stale
      }
  }
}

///|
/// Each editor has one value except Product association, which accepts
/// distinct Studio documents together. A new draft uses its own editor.
fn conflicting_setup_choices(rows : ReadOnlyArray[SetupAdvice]) -> Bool {
  let steps : Map[String, Bool] = Map([])
  let links : Map[CatalogSource, Bool] = Map([])
  for row in rows {
    let step = row.step()
    if row.choice is Link(product, _) {
      guard product.source is Some(source) &&
        !steps.contains(step) &&
        !links.contains(source) else {
        return true
      }
      links[source] = true
    } else {
      if steps.contains(step) ||
        (row.choice is DraftProduct(_, _) && !links.is_empty()) {
        return true
      }
      steps[step] = true
    }
  }
  false
}

///|
/// Preserve row order and reject choices that would overwrite another row.
pub fn review_setup_advice(
  report : SetupReport,
  rows : ReadOnlyArray[SetupAdvice],
) -> Result[ReadOnlyArray[SetupAdvice], String] {
  let selected = rows.filter(r => r.selected)
  if selected.is_empty() {
    return Err("Select a suggestion or continue manually.")
  }
  for row in selected {
    if row.problem(report) is Some(problem) {
      return Err(problem)
    }
  }
  if conflicting_setup_choices(selected) {
    return Err("Choose distinct links and one suggestion for each other step.")
  }
  Ok(selected)
}

///|
/// Keep the previous component input when the user temporarily chooses a
/// whole product. Only the active scope participates in review and save.
pub fn SetupAdvice::edit(
  self : SetupAdvice,
  choice : SetupChoice,
) -> SetupAdvice {
  let previous_component = match self.choice {
    Link(_, Some(value)) | DraftProduct(_, Some(value)) => value
    _ => self.previous_component
  }
  { ..self, choice, previous_component, selected: !(choice is Owner(None, _)), }
}
