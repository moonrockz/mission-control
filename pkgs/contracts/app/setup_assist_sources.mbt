///|
/// A new document needs an available Studio catalog.
pub fn SetupAssistOffer::can_create(self : SetupAssistOffer) -> Bool {
  self.report.workspace is Some(_) &&
  self.report.project is Some(_) &&
  self.report.associations.writable &&
  self.report.notice is None
}

///|
/// Inspect Studio documents from this checkout only. A saved link can
/// refer to another checkout with the same document path.
fn SetupReport::assist_document(
  self : SetupReport,
  product : SetupProduct,
) -> ProductResourceKind? {
  guard product.source is Some(source) &&
    !self.associations.unavailable.contains(source) &&
    self.project.map(p => p.id) == Some(source.target.project) &&
    self.workspace.map(w => w.id) == Some(source.target.workspace) else {
    return None
  }
  // Reports from before Project associations contained only Products.
  if self.associations.nodes.is_empty() {
    return Some(Product)
  }
  self.associations.node(product).map(node => node.kind)
}

///|
fn SetupReport::product_name_taken(self : SetupReport, name : String) -> Bool {
  let key = name.trim().to_owned().to_lower()
  self.catalog.iter().any(p => p.name.trim().to_owned().to_lower() == key) ||
  self.data.products
  .iter()
  .any(link => link.product.name.trim().to_owned().to_lower() == key)
}

///|
fn product_source(index : Int32) -> String {
  "product-" + index.to_string()
}

///|
fn SetupAssistOffer::factory_agent(
  self : SetupAssistOffer,
  provider : String,
) -> FactoryAgentId? {
  guard self.report.repo_setup is Some(status) &&
    status.factory is NotInstalled &&
    status.agents.is_empty() else {
    return None
  }
  FactoryAgentId::parse(provider)
}

///|
fn SetupAssistOffer::teams(self : SetupAssistOffer) -> Array[Party] {
  guard self.report.data.person() is Some(person) else { return [] }
  let teams : Map[Party, Bool] = Map([])
  let joined : Map[Party, Bool] = Map([])
  for row in self.report.data.records {
    if row.party.kind is Team {
      teams[row.party] = true
    }
    if row.party == person && row.relation is Some(MemberOf(team)) {
      joined[team] = true
    }
  }
  teams.keys().filter(p => !joined.contains(p)).to_array()
}

///|
/// Disclose only sources present in this offer. Names and paths stay local.
pub fn SetupAssistOffer::sources(
  self : SetupAssistOffer,
) -> Array[SetupAssistSource] {
  let result : Array[SetupAssistSource] = []
  for i, product in self.report.catalog {
    if product.source is Some(s) &&
      self.report.assist_document(product) is Some(kind) {
      result.push({
        id: product_source(i),
        label: kind.label() + " document · " + product.name,
        detail: s.bundle + s.document,
      })
    }
  }
  if self.report.discovery.contains("README.md") && !result.is_empty() {
    result.push({
      id: "readme",
      label: "README.md",
      detail: "Check which selected Studio documents it links to.",
    })
  }
  if self.report.project is Some(p) {
    result.push({
      id: "repository",
      label: "Repository · " + p.name,
      detail: self.report.discovery,
    })
  }
  if self.report.data.account is Some(a) && !a.identities.is_empty() {
    result.push({
      id: "profile",
      label: "My profile",
      detail: "Whether a verified GitHub identity is linked. Logins stay local.",
    })
  }
  if !self.teams().is_empty() {
    result.push({
      id: "teams",
      label: "My teams",
      detail: "Teams available for review. Names and memberships stay local.",
    })
  }
  if self.providers.iter().any(p => self.factory_agent(p) is Some(_)) {
    result.push({
      id: "factory",
      label: "Skills & factory",
      detail: "Whether the selected agent has a setup option for this checkout.",
    })
  }
  result
}

///|
/// Start with the product evidence visible in the reference. Other sources are opt-in.
pub fn SetupAssistOffer::initial_selection(
  self : SetupAssistOffer,
) -> SetupAssistSelection {
  let sources = self
    .sources()
    .filter(s => s.id.has_prefix("product-") || s.id == "readme")
  {
    stamp: self.stamp,
    provider: self.providers.get(0).unwrap_or(""),
    sources: ReadOnlyArray::from_array(sources.map(s => s.id)),
    work: "",
    title: "",
  }
}

///|
/// Changing an input always produces a separate selection.
pub fn SetupAssistSelection::toggle(
  self : SetupAssistSelection,
  id : String,
) -> SetupAssistSelection {
  let sources = if self.sources.contains(id) {
    self.sources.filter(s => s != id)
  } else {
    ReadOnlyArray::from_array([..self.sources, id])
  }
  { ..self, sources, }
}

///|
/// Restrict optional provider input to a short description of work. No paths,
/// addresses, environment assignments, pasted keys or multiline blocks.
fn work_problem(work : String) -> String? {
  if work.length() > 500 {
    return Some("Describe your work in 500 characters or fewer.")
  }
  let lower = work.to_lower()
  let blocked = [
    "password", "passphrase", "token", "private key", "secret", "bearer", "api key",
    "apikey", "credential", "github pat", "ssh-rsa", "authorization", "cookie", "access key",
    "sk-", "akia", "-----",
  ]
  if blocked.iter().any(word => lower.contains(word)) ||
    work
    .iter()
    .any(c => is_control_char(c) || "@/\\:=_<>$%".contains(c.to_string())) ||
    work.split(" ").any(part => part.length() > 32) {
    return Some(
      "Describe responsibilities in plain words. Remove private details, links and credentials.",
    )
  }
  None
}

///|
fn setup_input_problem(name : String) -> Bool {
  name.length() > 80 || check_single_line(name, 80) is Some(_)
}

///|
/// Return an actionable local problem before a provider can run.
/// The server repeats this check with its current offer.
pub fn SetupAssistSelection::problem(
  self : SetupAssistSelection,
  offer : SetupAssistOffer,
) -> String? {
  self.disclosure(offer).problem
}

///|
/// The available sources, outgoing facts and any refusal for a single render.
pub struct SetupDisclosure {
  sources : Array[SetupAssistSource]
  candidates : Array[SetupAssistCandidate]
  problem : String?
}

///|
/// Build the candidate list once for both disclosure and validation.
pub fn SetupAssistSelection::disclosure(
  self : SetupAssistSelection,
  offer : SetupAssistOffer,
) -> SetupDisclosure {
  let preview = self.manual_disclosure(offer)
  if self.stamp == offer.stamp && !offer.providers.contains(self.provider) {
    { ..preview, problem: Some("Choose an available read-only provider."), }
  } else {
    preview
  }
}

///|
/// Project the same reviewed local facts for a user-run request. This does
/// not qualify a provider or authorize any automatic submission.
pub fn SetupAssistSelection::manual_disclosure(
  self : SetupAssistSelection,
  offer : SetupAssistOffer,
) -> SetupDisclosure {
  let sources = offer.sources()
  let candidates = offer.candidates(self)
  {
    sources,
    candidates,
    problem: self.check_sources(offer, sources, candidates.length()),
  }
}

///|
fn SetupAssistSelection::check_sources(
  self : SetupAssistSelection,
  offer : SetupAssistOffer,
  sources : Array[SetupAssistSource],
  count : Int32,
) -> String? {
  if self.stamp != offer.stamp {
    return Some("Setup changed. Check the sources again.")
  }
  let available : Map[String, Bool] = Map([])
  for source in sources {
    available[source.id] = true
  }
  let seen : Map[String, Bool] = Map([])
  for id in self.sources {
    if seen.contains(id) || !available.contains(id) {
      return Some("Check the selected sources again.")
    }
    seen[id] = true
  }
  if !self.title.is_empty() &&
    (!offer.can_create() || setup_input_problem(self.title)) {
    return Some(
      "Check the catalog and enter a product name of 1 to 80 characters.",
    )
  }
  if !self.title.is_empty() && offer.report.product_name_taken(self.title) {
    return Some(
      "This product is already in the catalog. Clear the name and review the existing product.",
    )
  }
  if work_problem(self.work) is Some(problem) {
    return Some(problem)
  }
  if count > 256 {
    return Some("Choose fewer sources and try again.")
  }
  if count == 0 {
    return Some(
      "Choose a relevant source or describe your work. You can also continue manually.",
    )
  }
  None
}

///|
/// Keep the provider projection and local review tied to the same option.
priv struct SetupOption {
  candidate : SetupAssistCandidate
  row : SetupAdvice
}

///|
fn SetupAssistOffer::options(
  self : SetupAssistOffer,
  input : SetupAssistSelection,
) -> Array[SetupOption] {
  let options : Array[SetupOption] = []
  let report = self.report
  let selected : Map[String, Bool] = Map([])
  for id in input.sources {
    selected[id] = true
  }
  let enabled = fn(id : String) { selected.contains(id) }
  fn add(
    id : String,
    fact : String,
    choice : SetupChoice,
    evidence : String,
    detail : String,
    selected : Bool,
  ) {
    options.push({
      candidate: { id, fact, },
      row: { choice, evidence, detail, selected, previous_component: "", },
    })
  }
  let linked = report.links()
  let readme = enabled("readme") && report.discovery.contains("README.md")
  let matches : Map[Int32, Bool] = Map([])
  for i in self.readme {
    if enabled(product_source(i)) {
      matches[i] = true
    }
  }
  let overviews : Map[CatalogSource, ProductOverview] = Map([])
  for info in report.overviews {
    if !overviews.contains(info.source) {
      overviews[info.source] = info
    }
  }
  let owned : Map[CatalogSource, Bool] = Map([])
  for record in report.data.records {
    if record.relation is Some(Owns({ source: Some(source), .. })) {
      owned[source] = true
    }
  }
  for i, product in report.catalog {
    let id = product_source(i)
    guard input.title.is_empty() &&
      enabled(id) &&
      product.source is Some(source) &&
      report.assist_document(product) is Some(kind) &&
      overviews.get(source) is Some(info) else {
      continue
    }
    let citation = source.bundle + source.document
    let points_here = readme && matches.contains(i)
    let reference = if points_here {
      " README.md links to this document."
    } else {
      ""
    }
    if !linked.iter().any(link => link.product.same_product(product)) {
      add(
        id,
        "Existing Studio " + kind.label() + " in this checkout." + reference,
        Link(product, None),
        citation,
        kind.label() + " · " + info.description + reference,
        report.associations.nodes.is_empty() &&
        points_here &&
        matches.length() == 1,
      )
    }
    if info.owner is Some(owner) &&
      !owner.trim().is_empty() &&
      !owned.contains(source) {
      add(
        "owner-" + i.to_string(),
        kind.label() + " has an owner label. Ask for its type.",
        Owner(None, owner),
        citation,
        "Owner · " +
        owner +
        ". Confirm the record type. No membership is implied.",
        false,
      )
    }
  }
  if self.can_create() && !input.title.is_empty() {
    add(
      "create",
      "The user supplied a new product name with no catalog match.",
      DraftProduct(input.title, None),
      "Your product name",
      input.title,
      false,
    )
  }
  if enabled("repository") && report.project is Some(p) {
    add(
      "repository",
      "A registered repository was discovered.",
      Repository(report.workspace.map(ws => ws.path).unwrap_or(p.path)),
      p.name,
      report.discovery,
      false,
    )
  }
  if enabled("profile") && report.data.account is Some(a) {
    for i, identity in a.identities {
      add(
        if i == 0 {
          "profile"
        } else {
          "profile-" + i.to_string()
        },
        "A verified identity is linked. Review the profile.",
        VerifiedProfile(identity),
        "Account · Verified GitHub identity",
        "@" +
        identity.login +
        a.person.map(p => " · " + p.label()).unwrap_or(""),
        false,
      )
    }
  }
  if enabled("teams") {
    for i, team in self.teams() {
      add(
        "team-" + i.to_string(),
        "An existing team is available. Ask about membership.",
        Teams(team),
        "People & teams",
        team.label(),
        false,
      )
    }
  }
  if enabled("factory") && self.factory_agent(input.provider) is Some(agent) {
    add(
      "factory",
      "Factory is absent and supports the selected provider.",
      Factory(agent),
      "Repository · Skills & factory",
      agent.label() + " is available for setup.",
      false,
    )
  }
  if !input.work.trim().is_empty() && report.data.persona is None {
    for (key, label) in setup_personas() {
      add(
        "persona-" + key,
        "Suggest " + label + " only if supported by the work description.",
        DefaultPersona(key),
        "Your work description",
        input.work,
        false,
      )
    }
  }
  options
}

///|
/// Project only fixed facts and opaque references to the provider.
pub fn SetupAssistOffer::candidates(
  self : SetupAssistOffer,
  input : SetupAssistSelection,
) -> Array[SetupAssistCandidate] {
  self.options(input).map(o => o.candidate)
}

///|
/// Ignore unknown, repeated or deselected references. Never use generated prose.
pub fn SetupAssistOffer::review(
  self : SetupAssistOffer,
  input : SetupAssistSelection,
) -> Array[SetupAdvice] {
  guard self.providers.contains(input.provider) else { return [] }
  self.manual_review(input)
}

///|
/// Resolve manually supplied picks against this exact local selection.
/// Never accept provider text, new choices or a changed source stamp.
pub fn SetupAssistOffer::manual_review(
  self : SetupAssistOffer,
  input : SetupAssistSelection,
) -> Array[SetupAdvice] {
  guard input.manual_disclosure(self).problem is None else { return [] }
  let chosen = self
    .options(input)
    .filter(o => self.picks.contains(o.candidate.id))
  let ambiguous = chosen.filter(o => o.row.choice is DefaultPersona(_)).length() >
    1
  chosen
  .filter(o => !(ambiguous && o.row.choice is DefaultPersona(_)))
  .map(o => o.row)
}
