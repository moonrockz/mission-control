///|
priv struct SetupSession {
  host : Host
  server : ServerInfo
  mut report : @app.SetupReport
  mut ended : Bool
  mut suggestions : SetupSuggestions?
  mut draft : ReadOnlyArray[@app.SetupAdvice]
}

///|
async fn SetupSession::ask(
  self : SetupSession,
  prompt : String,
) -> String raise LaunchFailure {
  if self.ended {
    return ""
  }
  match self.host.setup_answer(prompt) {
    Some(text) => text
    None => {
      self.ended = true
      ""
    }
  }
}

///|
async fn Host::setup_answer(
  self : Host,
  prompt : String,
) -> String? raise LaunchFailure {
  (self.write)(Stdout(prompt))
  guard self.read_stdin_line is Some(read) else { return None }
  let line = read() catch {
    _ => raise Refused("Could not read the setup answer.")
  }
  match line {
    Some(Line(text)) => Some(text.trim().to_owned())
    Some(Oversized) => raise Refused("The setup answer is too long.")
    None => None
  }
}

///|
async fn SetupSession::choose(
  self : SetupSession,
  prompt : String,
  options : Array[String],
  enter~ : String = "skip",
) -> Int32? raise LaunchFailure {
  for i, label in options {
    (self.host.write)(Stdout("\{i+1}. \{label}"))
  }
  let answer = self.ask(prompt + " (number or Enter to " + enter + ")")
  if answer == "" {
    return None
  }
  for i, label in options {
    if answer == (i + 1).to_string() || answer.to_lower() == label.to_lower() {
      return Some(i)
    }
  }
  raise Refused("Choose a listed answer. Run setup again to resume.")
}

///|
async fn SetupSession::save(
  self : SetupSession,
  action : @app.SetupAction,
) -> Unit raise LaunchFailure {
  // A closed pipe is not an answer to a skip or save prompt.
  if self.ended {
    return
  }
  let previous = self.report
  self.report = self.host.call(self.server, @app.guided_setup, {
    project: self.report.project.map(p => p.id),
    workspace: self.report.workspace.map(ws => ws.id),
    action,
  })
  self.after_setup_change(previous, action)
}

///|
fn setup_status(report : @app.SetupReport) -> String {
  let lines = [
    "Home · Today · " +
    report.data.persona.unwrap_or("Default persona not saved"),
    "Knowledge · " +
    report.project
    .map(p => {
      p.name + " · " + report.workspace.map(ws => ws.path).unwrap_or(p.path)
    })
    .unwrap_or("No repository selected"),
    report.discovery,
    "Config DB · Product catalog",
  ]
  if report.repo_setup is Some(rs) {
    lines.push("Skills & factory · " + repo_bundle_label(rs.factory))
    if !rs.agents.is_empty() {
      lines.push(
        "Factory agents · " +
        rs.agents.iter().map(a => a.id()).join(", ") +
        rs.profile.map(p => " · profile " + p.id()).unwrap_or(""),
      )
    }
    if !(rs.openspec is NotInstalled) {
      lines.push(
        "OpenSpec schema · " +
        rs.openspec_schema.map(s => s.id() + " · ").unwrap_or("") +
        repo_bundle_label(rs.openspec),
      )
    }
    if !(rs.gitattributes is NotInstalled) {
      lines.push(".gitattributes · " + repo_bundle_label(rs.gitattributes))
    }
  }
  if report.data.account is Some(a) {
    if a.person is Some(person) {
      lines.push("Account · Individual · " + person.label())
    } else {
      lines.push("Account · No directory record")
    }
    for id in a.identities {
      lines.push(
        "GitHub · @" +
        id.login +
        " · ID " +
        id.id +
        " · Verified at link time",
      )
    }
    for l in report.data.records {
      if Some(l.party) == a.person && l.relation is Some(MemberOf(team)) {
        lines.push("My teams · " + team.label())
      }
    }
  }
  for p in report.catalog {
    lines.push("Workspace product · " + p.name)
  }
  for link in report.links() {
    lines.push(
      link.product.name +
      link.component.map(c => " includes " + c).unwrap_or(""),
    )
  }
  if report.links().is_empty() {
    lines.push("No product linked yet.")
  }
  lines.push("People · Directory")
  for record in report.data.records {
    lines.push(record.summary())
  }
  if report.data.records.is_empty() {
    lines.push("No people or teams saved yet.")
  }
  for skip in report.data.skipped {
    if skip.project == report.project.map(p => p.id) || skip.project is None {
      if skip.step != "later" && skip.step != "finished" {
        lines.push("Skipped for now · " + skip.step)
      }
    }
  }
  if report.notice is Some(reason) {
    lines.push(reason)
  }
  lines.push(
    "Resume with mission-control setup or open the setup checklist in Home.",
  )
  lines.push(
    "Review a repository first with mission-control setup --existing PATH, --starter NAME or --demo NAME. See setup --help for all choices.",
  )
  lines.join("\n")
}

///|
fn repo_bundle_label(state : @app.RepoFactoryBundleState) -> String {
  match state {
    NotInstalled => "Not installed"
    Healthy(detail) => "Healthy (" + detail + ")"
    Outdated(detail) => "Outdated (" + detail + ")"
    NeedsAttention(problems) => "Needs attention: " + problems.iter().join("; ")
  }
}

///|
fn parse_cli_factory_agents(
  raw : String,
) -> ReadOnlyArray[@app.FactoryAgentId] raise LaunchFailure {
  let trimmed = raw.trim().to_owned()
  if trimmed == "all" {
    return @app.FactoryAgentId::all()
  }
  let chosen : Array[@app.FactoryAgentId] = []
  for part in trimmed.split(",") {
    let id = part.trim().to_owned()
    if id.is_empty() {
      raise Refused("Invalid agent list '\{raw}'.")
    }
    guard @app.FactoryAgentId::parse(id) is Some(agent) else {
      raise Refused("Unknown agent '\{id}'.")
    }
    if !chosen.contains(agent) {
      chosen.push(agent)
    }
  }
  guard !chosen.is_empty() else {
    raise Refused(
      "Choose at least one agent (for example claude,codex or all).",
    )
  }
  ReadOnlyArray::from_array(
    @app.FactoryAgentId::all().iter().filter(a => chosen.contains(a)).to_array(),
  )
}

///|
async fn SetupSession::factory(
  self : SetupSession,
  suggested? : @app.FactoryAgentId,
) -> Unit raise LaunchFailure {
  guard self.report.project is Some(project) &&
    self.report.workspace is Some(ws) else {
    raise Refused("Choose a repository first.")
  }
  let existing_agents = self.report.repo_setup
    .map(rs => rs.agents)
    .unwrap_or([])
  let default_agents_hint = if suggested is Some(agent) &&
    existing_agents.is_empty() {
    agent.id()
  } else if !existing_agents.is_empty() {
    existing_agents.iter().map(a => a.id()).join(",")
  } else {
    "claude,codex"
  }
  let agent_hint = @app.FactoryAgentId::all().iter().map(a => a.id()).join(", ")
  (self.host.write)(
    Stdout("Skills & factory · Available agents: \{agent_hint}, or all"),
  )
  let raw_agents = self.ask(
    "Agents (comma list, 'all', 'skip' to skip, or Enter for \{default_agents_hint})",
  )
  if raw_agents.to_lower() == "skip" {
    return self.save(Skip({ step: "factory", project: Some(project.id), }))
  }
  let agents = if raw_agents == "" {
    if !existing_agents.is_empty() {
      existing_agents
    } else {
      parse_cli_factory_agents(default_agents_hint)
    }
  } else {
    parse_cli_factory_agents(raw_agents)
  }
  let profiles = @app.FactoryProfileId::all()
  let profile_choice = self.choose(
    "Language profile",
    profiles.iter().map(p => p.label()).to_array(),
  )
  guard profile_choice is Some(pi) else {
    return self.save(Skip({ step: "factory", project: Some(project.id), }))
  }
  let profile = profiles[pi]
  let schemas = @app.OpenSpecSchemaId::all()
  let schema_choice = self.choose(
    "OpenSpec schema (optional)",
    ["Skip OpenSpec schema", ..schemas.iter().map(s => s.label()).to_array()],
  )
  let openspec_schema : @app.OpenSpecSchemaId? = match schema_choice {
    Some(si) if si > 0 => Some(schemas[si - 1])
    _ => None
  }
  let ga_answer = self.ask("Add LF line-ending rules to .gitattributes? [Y/n]")
  let update_gitattributes = ga_answer.to_lower() != "n"
  let run_openspec_init = if openspec_schema is Some(_) {
    self
    .ask("Run `openspec init` if OpenSpec CLI is available? [y/N]")
    .to_lower() ==
    "y"
  } else {
    false
  }
  let selection : @app.RepoFactorySelection = {
    agents,
    profile,
    openspec_schema,
    update_gitattributes,
    run_openspec_init,
  }
  if self.ended {
    return
  }
  self.save(PreviewFactorySetup(selection))
  guard self.report.factory_preview is Some(preview) else {
    raise Refused("Could not compute repository setup preview.")
  }
  if !preview.refusals.is_empty() {
    for refusal in preview.refusals {
      (self.host.write)(Stdout("Refusal · " + refusal))
    }
    raise Refused(
      "Resolve the reported issues before installing repository skills and factory tooling.",
    )
  }
  (self.host.write)(
    Stdout("Preview · \{preview.changes.length()} file change(s):"),
  )
  for change in preview.changes {
    let prefix = match change.kind {
      AddFile => "Create"
      ReplaceFile => "Update"
      RemoveFile => "Delete"
    }
    (self.host.write)(Stdout("  \{prefix} \{change.path}"))
  }
  for note in preview.notes {
    (self.host.write)(Stdout("Note · " + note))
  }
  if preview.changes.is_empty() && preview.notes.is_empty() {
    (self.host.write)(
      Stdout("Repository skills and factory tooling are already up to date."),
    )
    return
  }
  if self
    .ask("Apply these repository changes to \{project.name}? [y/N]")
    .to_lower() ==
    "y" {
    self.save(
      ApplyFactorySetup({
        target: { project: project.id, workspace: ws.id, },
        selection,
        preview_digest: preview.digest,
      }),
    )
  }
}

///|
fn setup_optional(value : String) -> String? {
  if value.is_empty() {
    None
  } else {
    Some(value)
  }
}

///|
async fn SetupSession::product(self : SetupSession) -> Unit raise LaunchFailure {
  let products = self.report.choices()
  let labels = products.map(p => p.label())
  let choice = self.choose(
    "Product catalog · Trace code",
    ["Create a product", ..labels, "Search products"],
  )
  guard choice is Some(index) else {
    return self.save(
      Skip({ step: "product", project: self.report.project.map(p => p.id), }),
    )
  }
  if index == 0 {
    let title = self.ask("Product name")
    let component = setup_optional(
      self.ask("Component name (Enter for the whole product)"),
    )
    self.create_product(title, component)
    return
  }
  let product = if index > products.length() {
    let query = self.ask("Product name or source").to_lower()
    let matches = products.filter(p => p.label().to_lower().contains(query))
    if matches.is_empty() {
      (self.host.write)(Stdout("No matching products."))
      return
    }
    guard self.choose("Inspect a product", matches.map(p => p.label()))
      is Some(i) else {
      return
    }
    matches[i]
  } else {
    products[index - 1]
  }
  for link in self.report.data.records {
    if link.relation is Some(Owns(p)) && p.same_product(product) {
      (self.host.write)(Stdout(link.summary()))
    }
  }
  (self.host.write)(Stdout(product.label()))
  if self.report.overview(product) is Some(o) {
    (self.host.write)(
      Stdout(
        o.description +
        "\nOwner · " +
        o.owner.unwrap_or("Unassigned") +
        "\nComponents · " +
        o.components.iter().to_array().join(", "),
      ),
    )
  }
  let component = setup_optional(self.ask("Component (optional)"))
  self.link_product(product, component)
}

///|
async fn SetupSession::create_product(
  self : SetupSession,
  title : String,
  component : String?,
) -> Unit raise LaunchFailure {
  guard self.report.workspace is Some(_) else {
    raise Refused("Choose a repository first.")
  }
  let bundle = setup_optional(self.ask("Bundle directory (default kb)")).unwrap_or(
    "kb",
  )
  let document = setup_optional(self.ask("Document path (default /product.md)")).unwrap_or(
    "/product.md",
  )
  let description = setup_optional(self.ask("Description (optional)"))
  let version = setup_optional(self.ask("Version (optional)"))
  if self.ended {
    return
  }
  self.save(
    PreviewCreation({
      component,
      draft: @app.setup_product_draft(
        title, description, bundle, document, version,
      ),
    }),
  )
  guard self.report.creation is Some(review) &&
    review.preview
    is Available(
      markdown~,
      target_bundle~,
      target_path~,
      additional_files~,
      findings~,
    ) else {
    raise Refused("Review the product in Studio.")
  }
  if review.index_text is Some(text) && additional_files.get(0) is Some(file) {
    (self.host.write)(Stdout(file + "\n" + text))
  }
  (self.host.write)(Stdout(target_bundle + target_path + "\n" + markdown))
  if review.document is Some(child) {
    (self.host.write)(
      Stdout(target_bundle + child.path + "\n" + child.markdown),
    )
  }
  for finding in findings {
    (self.host.write)(Stdout(finding.message))
  }
  let summary = self.report.project.map(p => p.name).unwrap_or("") +
    " provides " +
    component.unwrap_or("the whole product") +
    " · " +
    title
  if self
    .ask(summary + "\nCreate the reviewed files and link this product? [y/N]")
    .to_lower() ==
    "y" {
    self.save(CreateReviewed(review))
  }
}

///|
async fn SetupSession::link_product(
  self : SetupSession,
  product : @app.SetupProduct,
  component : String?,
) -> Unit raise LaunchFailure {
  let target = self.report.project.map(p => p.name + " provides ").unwrap_or("")
  let summary = target +
    product.name +
    component.map(c => " includes " + c).unwrap_or("") +
    product.source
    .map(s => "\nStudio · " + s.bundle + s.document)
    .unwrap_or("")
  if self.ask(summary + "\nSave product in this instance? [y/N]").to_lower() ==
    "y" {
    self.save(
      Product({
        product,
        component,
        project: self.report.project.map(p => p.id),
      }),
    )
  }
}

///|
async fn SetupSession::party(self : SetupSession) -> Unit raise LaunchFailure {
  let parties = self.report.data.parties()
  let choice = self.choose(
    "People & teams · Directory records only, no login or invitation",
    ["Add a record", ..parties.map(p => p.kind.label() + " · " + p.label())],
  )
  guard choice is Some(index) else {
    return self.save(
      Skip({ step: "people", project: self.report.project.map(p => p.id), }),
    )
  }
  let party : @app.Party = if index == 0 {
    let kinds = @app.PartyKind::all()
    guard self.choose(
        "Record type",
        kinds.iter().map(k => k.label()).to_array(),
      )
      is Some(i) else {
      return
    }
    let name = self.ask("Name")
    let identifier = if kinds[i] is Individual {
      setup_optional(self.ask("Identifier for same-name people (optional)"))
    } else {
      None
    }
    { kind: kinds[i], name, identifier, }
  } else {
    parties[index - 1]
  }
  if index == 0 && self.report.data.has_party(party) {
    raise Refused(
      "Choose the existing record or give the new record a different identifier.",
    )
  }
  self.relationships(party, false)
}

///|
async fn SetupSession::relationships(
  self : SetupSession,
  party : @app.Party,
  personal : Bool,
  team? : @app.Party,
) -> Unit raise LaunchFailure {
  let data = self.report.data
  let choices = data.relationships(party, memberships_only=personal)
  if team is Some(target) {
    // Put the suggested team first. Only a manual toggle changes membership.
    for i, link in choices {
      if link.relation == Some(MemberOf(target)) {
        choices.swap(0, i)
        break
      }
    }
  }
  let mut toggled : ReadOnlyArray[@app.PartyLink] = []
  for ;; {
    let labels = choices.map(l => {
      (if data.records.contains(l) != toggled.contains(l) {
        "[x] "
      } else {
        "[ ] "
      }) +
      l.summary()
    })
    if labels.is_empty() {
      break
    }
    guard self.choose(
        "Toggle a relationship or review",
        ["Review changes", ..labels],
      )
      is Some(i) &&
      i > 0 else {
      break
    }
    let link = choices[i - 1]
    toggled = if toggled.contains(link) {
      toggled.filter(l => l != link)
    } else {
      ReadOnlyArray::from_array([..toggled, link])
    }
  }
  let edit = data.review_directory(party, toggled)
  let lines = [party.kind.label() + " · " + party.label()]
  for l in edit.add {
    lines.push("Add · " + l.summary())
  }
  for l in edit.remove {
    lines.push("Remove · " + l.summary())
  }
  (self.host.write)(Stdout(lines.join("\n")))
  if self.ask("Save changes in Config DB? [y/N]").to_lower() == "y" {
    self.save(Directory(edit))
  }
}

///|
async fn SetupSession::account(self : SetupSession) -> Unit raise LaunchFailure {
  let choices = [
    "Approve a device code on GitHub", "Enter a personal access token (hidden)",
    "Use my active GitHub CLI login", "Continue locally", "Check saved credentials and retry cleanup",
  ]
  let actions : Array[@app.GitHubIntent] = [Device, Token, Cli, Cancel, Storage]
  if self.report.data.account is Some(a) {
    for id in a.identities {
      choices.push("Disconnect @" + id.login)
      actions.push(Disconnect(id.id))
    }
  }
  let linked : Array[@app.GitHubIdentity] = []
  if self.report.data.account is Some(a) {
    for id in a.identities {
      choices.push("Check a repository for @" + id.login + " · ID " + id.id)
      linked.push(id)
    }
  }
  choices.push(
    if self.report.data.person() is Some(_) {
      "Change my Individual"
    } else {
      "Choose my Individual (optional)"
    },
  )
  let index = self.choose("My profile", choices).unwrap_or(3)
  if index == 3 {
    if self.report.data.account is None {
      self.save(Skip({ project: None, step: "profile", }))
    }
    return
  }
  try {
    if index == choices.length() - 1 {
      self.own_individual()
    } else if index >= actions.length() {
      self.repository_reads(linked[index - actions.length()])
    } else {
      self.review_github(actions[index])
    }
  } catch {
    Refused(reason) => {
      (self.host.write)(
        Stdout(reason + " Reopen My profile to retry or continue locally."),
      )
      self.save(Status)
    }
    err => raise err
  }
}

///|
/// One answer to "Who are you?" in the directory.
priv enum PersonChoice {
  Existing(@app.Party)
  Fresh(@app.Party)
  NoRecord
}

///|
/// Choose a record or describe a new one. `alone` is the text of the answer
/// without a record, where that is possible. Nothing is saved here.
async fn SetupSession::choose_person(
  self : SetupSession,
  people : ArrayView[@app.Party],
  alone? : String,
) -> PersonChoice? raise LaunchFailure {
  let choices = [
    "Create my directory record",
    ..people.iter().map(p => p.label()).collect(),
  ]
  if alone is Some(text) {
    choices.push(text)
  }
  for ;; {
    guard self.choose("My own Individual", choices) is Some(i) else {
      return None
    }
    if i > people.length() {
      return Some(NoRecord)
    }
    if i > 0 {
      return Some(Existing(people[i - 1]))
    }
    let person : @app.Party = {
      kind: Individual,
      name: self.ask("Name"),
      identifier: setup_optional(self.ask("Identifier (optional)")),
    }
    if !people.contains(person) {
      return Some(Fresh(person))
    }
    (self.host.write)(
      Stdout("Choose the existing record or enter a distinct identifier."),
    )
  }
}

///|
/// Select or change the Individual of the Account after a review.
async fn SetupSession::own_individual(
  self : SetupSession,
) -> Unit raise LaunchFailure {
  let data = self.report.data
  let before = data.person()
  let people = data
    .parties()
    .filter(p => p.kind is Individual && Some(p) != before)
  guard self.choose_person(people) is Some(Existing(person) | Fresh(person)) else {
    return
  }
  let lines = ["Individual · " + person.label()]
  for link in data.records {
    if link.touches(person) && link.relation is Some(_) {
      lines.push(link.summary())
    }
  }
  if before is Some(before) {
    lines.push("Replaces · " + before.label())
  }
  lines.push("Your linked identities stay. This choice grants no permissions.")
  (self.host.write)(Stdout(lines.join("\n")))
  guard self.ask("This is me? [y/N]").to_lower() == "y" else { return }
  if !data.has_party(person) {
    self.save(Record({ party: person, relation: None, }))
  }
  self.save(ChooseIndividual({ person, before, }))
}

///|
async fn SetupSession::review_github(
  self : SetupSession,
  action : @app.GitHubIntent,
) -> Unit raise LaunchFailure {
  let session = self.host.launcher.github(self.server)
  let result = Ok(self.run_review(session, action)) catch { err => Err(err) }
  if !(result is Ok(Some(_))) {
    ignore((session.send)(Cancel) catch { _ => Cancelled })
  }
  match result {
    Ok(Some(message)) => {
      (self.host.write)(Stdout(message))
      self.save(Status)
      if action is (Device | Token | Cli | Storage) &&
        self.report.data.account is Some(owner) &&
        !owner.identities.is_empty() {
        (self.host.write)(
          Stdout(
            "To check a repository, choose My profile and select Check a repository for your linked login.",
          ),
        )
      }
    }
    Ok(None) => ()
    Err(err) => raise err
  }
}

///|
async fn SetupSession::repository_reads(
  self : SetupSession,
  user : @app.GitHubIdentity,
) -> Unit raise LaunchFailure {
  let known = self.report.github_repositories()
  let repository = if known.is_empty() {
    self.ask("GitHub repository (owner/name or Enter to skip)")
  } else {
    guard self.choose(
        "GitHub repository",
        [..known.map(r => r.to_string()), "Enter owner/name"],
      )
      is Some(i) else {
      return
    }
    if i == known.length() {
      self.ask("GitHub repository (owner/name)")
    } else {
      known[i].to_string()
    }
  }
  guard !repository.is_empty() else { return }
  let lists = []
  for list in @app.GitHubList::all() {
    if self.ask("Include " + list.label() + "? [y/N]").to_lower() == "y" {
      lists.push(list)
    }
  }
  guard !lists.is_empty() else { return }
  guard self.choose("Verify @" + user.login, [
      "Personal access token (hidden)", "Approve on GitHub", "Use saved credential if available",
    ])
    is Some(i) else {
    return
  }
  let credential : @app.GitHubReadMethod = match i {
    0 => Pat
    1 => Device
    _ => Saved
  }
  let plan = @app.GitHubReadPlan(
    user.id,
    repository,
    ReadOnlyArray::from_array(lists),
    credential,
  ) catch {
    _ => raise Refused("Use owner/name and choose at least one list.")
  }
  self.review_github(PrepareReads(plan))
}

///|
/// Only a completed confirmation consumes the server review.
async fn SetupSession::run_review(
  self : SetupSession,
  session : GitHubSession,
  action : @app.GitHubIntent,
) -> String? raise LaunchFailure {
  let send = session.send
  let write = async fn(text : String) noraise {
    (self.host.write)(Stdout(text))
  }
  if action is PrepareReads(plan) && plan.credential is Pat {
    write("Enter a fresh token for this check only. It will not be saved.")
  }
  if action is Token {
    write(
      "Use your own token. Mission Control asks GitHub for your login and ID. No repository access is needed. Saving is optional.",
    )
  }
  let mut reply = send(action)
  if reply is Storage(status) {
    if status.cleanup &&
      self.ask("Retry removing retired credentials? [y/N]").to_lower() == "y" {
      reply = send(Cleanup)
    }
    guard reply is Storage(state) else {
      raise Refused("Storage status unavailable.")
    }
    write(
      if state.available {
        "Secure store available."
      } else {
        "Secure store unavailable. Use temporary verification."
      },
    )
    let saved = []
    if self.report.data.account is Some(a) {
      for id in a.identities {
        write("@" + id.login + " · " + state.label(id.id))
        if state.saved.contains(id.id) {
          saved.push(id)
        }
      }
    }
    if state.cleanup {
      write("Cleanup pending. Unlock the store and retry.")
    }
    guard !saved.is_empty() &&
      self.choose(
        "Review a saved identity",
        saved.map(id => "Reuse saved credential for @" + id.login),
      )
      is Some(i) else {
      return None
    }
    reply = send(Reuse(saved[i].id))
  }
  if reply is Pending(_, _) {
    write(
      "Enter the code at https://github.com/login/device. Press Q to cancel.",
    )
    write(
      "Press C to copy the code or O to copy and open GitHub. Clipboard history may keep a copy.",
    )
    write(
      "Check your GitHub login and approve only the request you started for Moonrockz Mission Control.",
    )
    write(
      if action is PrepareReads(_) {
        "Return to this terminal to review the repository and lists before checking access."
      } else {
        "Return to this terminal to review your login and ID. Nothing is linked until you confirm here."
      },
    )
  }
  for ;; {
    guard reply is Pending(code, ms) else { break }
    let key = (session.prompt)(code, ms)
    match key {
      Cancel => {
        write("Device approval cancelled. Choose My profile to start again.")
        return None
      }
      Poll => reply = send(Poll)
      Copy | CopyAndOpen => {
        let copied = self.host.launcher.copy_to_clipboard(code.display())
          is Copied
        write(
          if copied {
            "Copied."
          } else {
            "Could not copy. Enter the code manually on GitHub."
          },
        )
        // A clipboard helper can outlive the approval.
        reply = send(Poll)
        if copied &&
          key is CopyAndOpen &&
          reply is Pending(current, _) &&
          current == code {
          if !(self.host.launcher.open_browser(
              "https://github.com/login/device",
            )
            is Opened) {
            write("Open https://github.com/login/device in your browser.")
          }
        }
      }
    }
  }
  if action is PrepareReads(plan) {
    guard reply is ReadReview(user, selected) &&
      plan == selected &&
      user.id == plan.subject.to_string() else {
      raise Refused("Verify the linked GitHub identity again.")
    }
    write("@" + user.login + " · ID " + user.id + " · " + plan.summary())
    write("Checks list access only. No content is imported or saved.")
    guard self.ask("Check selected reads? [y/N]").to_lower() == "y" else {
      return None
    }
    guard send(CheckReads) is ReadResult(report) &&
      report.matches(plan) &&
      report.identity == user else {
      raise Refused("Review repository access again.")
    }
    let lines = [report.heading()]
    for list in @app.GitHubList::all() {
      lines.push(list.label() + " · " + report.result(list).label())
    }
    return Some(lines.join("\n"))
  }
  for ;; {
    if reply is Select(verified) {
      write(
        "GitHub · @" +
        verified.identity.login +
        " · ID " +
        verified.identity.id,
      )
      if action is (Token | Device) {
        write(
          "Wrong GitHub account? Do not confirm the link. Enter cancels at the final review.",
        )
      }
      let target = match verified.account {
        Some({ person: Some(person), .. }) => PersonChoice::Existing(person)
        _ => {
          guard self.choose_person(
              verified.people(),
              alone="Link without a directory record",
            )
            is Some(choice) else {
            return None
          }
          choice
        }
      }
      let remember = if verified.can_remember {
        self
        .ask(
          "Save the credential in this computer’s secure store for reuse? [y/N]",
        )
        .to_lower() ==
        "y"
      } else {
        write(
          "Secure saving is unavailable for this method or store. Verification is temporary.",
        )
        false
      }
      reply = send(
        match target {
          Existing(person) => Select(person, existing=true, remember~)
          Fresh(person) => Select(person, existing=false, remember~)
          NoRecord => SelectAccount(remember~)
        },
      )
    }
    guard reply is Review(review) else { raise Refused("Review unavailable.") }
    let id = review.identity
    write("Instance · " + self.server.instance.to_string())
    write(
      "GitHub · @" +
      id.login +
      " · ID " +
      id.id +
      review.person.map(p => " · " + p.label()).unwrap_or(""),
    )
    for l in review.relationships {
      write(l.summary())
    }
    write(review.effect())
    if !review.disconnect {
      write("Enter B to go back and change your selection.")
    }
    let answer = self.ask(review.confirmation() + "? [y/N]").to_lower()
    if !review.disconnect && answer == "b" {
      reply = send(Reselect)
      continue
    }
    if answer != "y" {
      return None
    }
    guard send(Confirm(existing=review.existing, remember=review.remember))
      is Finished(message) else {
      raise Refused("Check Account for the result.")
    }
    return Some(message)
  }
}

///|
async fn SetupSession::preview_personas(self : SetupSession) -> Unit noraise {
  (self.host.write)(
    Stdout(
      "Today preview · Engineers see assignments first. Engineering leads see stuck runs, architects see components, product owners see linked work and directors of engineering see work off plan. Directors of product see portfolio priorities. Team leads see blockers and assignments.",
    ),
  )
}

///|
async fn SetupSession::guide(self : SetupSession) -> Unit raise LaunchFailure {
  (self.host.write)(Stdout(setup_status(self.report)))
  let personas = @app.setup_personas()
  let mut assisted = false
  let mut first = true
  while !self.ended {
    let step = if first &&
      self.report.data.persona is None &&
      !self.report.data.skipped.iter().any(s => s.step == "persona") {
      Some(0)
    } else {
      self.choose(
        if self.draft.is_empty() {
          "Setup checklist"
        } else {
          "Setup checklist · Unsaved draft in Assist setup"
        },
        [
          "Default persona", "Repository", "Product catalog", "People & teams", "Review setup",
          "My profile", "My teams", "Skills & factory", "Assist setup",
        ],
        enter="finish later",
      )
    }
    first = false
    match step {
      None => {
        if !assisted {
          self.save(
            Skip({ project: self.report.project.map(p => p.id), step: "later", }),
          )
        }
        break
      }
      Some(0) => {
        self.preview_personas()
        match
          self.choose(
            "Default persona · Personalize Today without changing permissions",
            [..personas.map(p => p.1), "Assist setup"],
          ) {
          Some(i) if i == personas.length() => {
            assisted = true
            self.assist()
          }
          Some(i) => self.save(Persona(personas[i].0))
          None => self.save(Skip({ project: None, step: "persona", }))
        }
      }
      Some(1) => {
        let path = self.ask(
          "Local folder to register on this computer (Enter to skip)",
        )
        if path == "" {
          self.save(Skip({ project: None, step: "repository", }))
        } else {
          let folder = self.host.folder(@request.TargetPath(path)) catch {
            _ => raise Refused("Enter a local folder.")
          }
          self.save(Register(folder.to_string()))
        }
      }
      Some(2) => self.product()
      Some(3) => self.party()
      Some(5) => self.account()
      Some(6) =>
        match self.report.data.person() {
          Some(person) => self.relationships(person, true)
          None =>
            (self.host.write)(
              Stdout("Choose my Individual in My profile first."),
            )
        }
      Some(7) => self.factory()
      Some(8) => {
        assisted = true
        self.assist()
      }
      Some(_) => {
        if !self.draft.is_empty() {
          for item in self.draft {
            (self.host.write)(Stdout(item.preview(self.report)))
          }
          guard self.choose(
              "Unsaved draft",
              ["Back", "Discard draft and finish"],
              enter="go back",
            )
            is Some(1) else {
            continue
          }
        }
        self.save(
          Skip({
            project: self.report.project.map(p => p.id),
            step: "finished",
          }),
        )
        break
      }
    }
    (self.host.write)(Stdout(setup_status(self.report)))
  }
}

///|
async fn run_setup(
  host : Host,
  folder : String?,
  status : Bool,
  r : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, r)
  let path = match folder {
    Some(raw) => Some(host.folder(@request.TargetPath(raw)).to_string())
    None => None
  }
  let server = command.server() catch {
    err => return command.launch_failure(err)
  }
  let target = if status && path is Some(raw) {
    let found = host.call(server, @app.resolve_launch_target, raw) catch {
      err => return command.launch_failure(err)
    }
    guard found is Some(_) else {
      return command.writer.fail("No registered workspace contains " + raw)
    }
    found
  } else {
    None
  }
  let action : @app.SetupAction = match path {
    Some(raw) if !status => Register(raw)
    _ => Status
  }
  let report = host.call(server, @app.guided_setup, {
    project: target.map(t => t.project),
    workspace: target.map(t => t.workspace),
    action,
  }) catch {
    err => return command.launch_failure(err)
  }
  let session = SetupSession::{
    host,
    server,
    report,
    ended: false,
    suggestions: None,
    draft: [],
  }
  if !status {
    session.guide() catch {
      err => return command.launch_failure(err)
    }
  }
  { lines: [Stdout(setup_status(session.report))], exit: ExitCode::success(), }
}
