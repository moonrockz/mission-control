///|
priv struct SetupSession {
  host : Host
  server : ServerInfo
  mut report : @app.SetupReport
}

///|
async fn SetupSession::ask(
  self : SetupSession,
  prompt : String,
) -> String raise LaunchFailure {
  (self.host.write)(Stdout(prompt))
  guard self.host.read_stdin_line is Some(read) else { return "" }
  let line = read() catch {
    _ => raise Refused("Could not read the setup answer.")
  }
  match line {
    Some(Line(text)) => text.trim().to_owned()
    Some(Oversized) => raise Refused("The setup answer is too long.")
    None => ""
  }
}

///|
async fn SetupSession::choose(
  self : SetupSession,
  prompt : String,
  options : Array[String],
) -> Int32? raise LaunchFailure {
  for i, label in options {
    (self.host.write)(Stdout("\{i+1}. \{label}"))
  }
  let answer = self.ask(prompt + " (number or Enter to skip)")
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
  self.report = self.host.call(self.server, @app.guided_setup, {
    project: self.report.project.map(p => p.id),
    workspace: self.report.workspace.map(ws => ws.id),
    action,
  })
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
  lines.push("Config DB · People & structure")
  for record in report.data.records {
    lines.push(record.summary())
  }
  if report.data.records.is_empty() {
    lines.push("No people or teams saved yet.")
  }
  for skip in report.data.skipped {
    if skip.project == report.project.map(p => p.id) || skip.project is None {
      if skip.step != "later" {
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
  lines.join("\n")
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
    ["Create a product", ..labels],
  )
  guard choice is Some(index) else {
    return self.save(
      Skip({ step: "product", project: self.report.project.map(p => p.id), }),
    )
  }
  let product : @app.SetupProduct = if index == 0 {
    { name: self.ask("Product name"), source: None, }
  } else {
    products[index - 1]
  }
  let component = setup_optional(self.ask("Component (optional)"))
  let target = self.report.project.map(p => p.name + " provides ").unwrap_or("")
  let summary = target +
    product.name +
    component.map(c => " includes " + c).unwrap_or("")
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
  let parties : Array[@app.Party] = []
  for link in self.report.data.records {
    if !parties.contains(link.party) {
      parties.push(link.party)
    }
  }
  let choice = self.choose(
    "People & structure · Find owners in Home",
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
  let products = self.report.data.linked_products()
  let choices = [
    "No relationship",
    "Member of a team",
    "Part of a group",
    ..products.map(p => "Owns " + p.label()),
  ]
  let relation : @app.PartyRelation? = match
    self.choose("Relationship (optional)", choices) {
    None | Some(0) => None
    Some(1) =>
      Some(
        MemberOf({ kind: Team, name: self.ask("Team name"), identifier: None, }),
      )
    Some(2) => {
      let groups = @app.PartyKind::all()
        .iter()
        .filter(k => k != Individual)
        .to_array()
      guard self.choose("Group type", groups.map(k => k.label())) is Some(i) else {
        return
      }
      Some(
        PartOf({
          kind: groups[i],
          name: self.ask("Group name"),
          identifier: None,
        }),
      )
    }
    Some(i) => Some(Owns(products[i - 3]))
  }
  let link : @app.PartyLink = { party, relation, }
  if self
    .ask(link.summary() + "\nSave record in this instance? [y/N]")
    .to_lower() ==
    "y" {
    self.save(Record(link))
  }
}

///|
async fn SetupSession::guide(self : SetupSession) -> Unit raise LaunchFailure {
  (self.host.write)(Stdout(setup_status(self.report)))
  let roles = [
    "engineer", "engineering-lead", "architect", "product-owner", "engineering-director",
  ]
  let labels = [
    "Engineer", "Engineering lead", "Architect", "Product owner", "Engineering director",
  ]
  let mut first = true
  for ;; {
    let step = if first &&
      self.report.data.persona is None &&
      !self.report.data.skipped.iter().any(s => s.step == "persona") {
      Some(0)
    } else {
      self.choose("Setup checklist · Enter to finish later", [
        "Default persona", "Repository", "Product catalog", "People & teams", "Review setup",
      ])
    }
    first = false
    match step {
      None => break
      Some(0) =>
        match
          self.choose(
            "Default persona · Personalize Today without changing permissions",
            labels,
          ) {
          Some(i) => self.save(Persona(roles[i]))
          None => self.save(Skip({ project: None, step: "persona", }))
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
      Some(_) => break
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
  let session = SetupSession::{ host, server, report, }
  if !status {
    session.guide() catch {
      err => return command.launch_failure(err)
    }
  }
  { lines: [Stdout(setup_status(session.report))], exit: ExitCode::success(), }
}
