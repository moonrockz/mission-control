///|
/// Keep edits separate from the applied draft until the person accepts the preview.
priv struct SetupSuggestions {
  usage : @app.ClaudeMethod
  offer : @app.SetupAssistOffer
  selection : @app.SetupAssistSelection
  items : ReadOnlyArray[@app.SetupAdvice]
}

///|
async fn SetupSession::advice_request(
  self : SetupSession,
  action : @app.SetupAssistAction,
) -> @app.SetupAssistOffer? noraise {
  let request : @app.SetupAssistRequest = {
    project: self.report.project.map(p => p.id),
    workspace: self.report.workspace.map(ws => ws.id),
    action,
  }
  let send = async fn() raise LaunchFailure {
    self.host.call(self.server, @app.setup_assist, request)
  }
  let result = try {
    if action is Suggest(input) {
      guard self.host.launcher.wait_for_setup(send, self.host.read_stdin_line)
        is Some(answer) else {
        self.suggestions = None
        ignore(
          self.host.call(self.server, @app.setup_assist, {
            ..request,
            action: CancelSetupAssist(input.stamp),
          }),
        )
        (self.host.write)(
          Stdout("Request cancelled. Continue manually or reopen Assist setup."),
        )
        return None
      }
      answer
    } else {
      send()
    }
  } catch {
    failure => {
      // A transport timeout can leave the provider running on the server.
      if action is Suggest(input) {
        self.suggestions = None
        ignore(
          self.host.call(self.server, @app.setup_assist, {
            ..request,
            action: CancelSetupAssist(input.stamp),
          }),
        ) catch {
          _ => ()
        }
      }
      // Provider diagnostics can contain source material. Keep them off the terminal.
      (self.host.write)(Stdout(assist_problem(failure)))
      return None
    }
  }
  let expected = match action {
    Inspect => result.stamp
    Suggest(selection) => selection.stamp
    Recheck(stamp) | CancelSetupAssist(stamp) => stamp
  }
  if result.stamp != expected ||
    result.report.project.map(p => p.id) != self.report.project.map(p => p.id) ||
    result.report.workspace.map(ws => ws.id) !=
    self.report.workspace.map(ws => ws.id) {
    (self.host.write)(
      Stdout("Setup changed. Reopen Assist setup to check the sources again."),
    )
    return None
  }
  if action is Suggest(_) &&
    result.notice is Some(message) &&
    @app.safe_assist_failure(message) is Some(note) {
    (self.host.write)(Stdout(note))
    if !result.picks.is_empty() &&
      result.usage is Some(_) &&
      message == "Some suggestions did not match the selected sources." {
      return Some({ ..result, notice: None, })
    }
    return None
  }
  if result.notice is Some(_) || result.usage is None {
    (self.host.write)(
      Stdout(assist_problem(Refused(result.notice.unwrap_or("")))),
    )
    return None
  }
  Some(result)
}

///|
/// Source inspection and editing are local. Only Suggest answers can send a request.
async fn SetupSession::sources(
  self : SetupSession,
  offer : @app.SetupAssistOffer,
  initial : @app.SetupAssistSelection,
) -> SetupSuggestions? raise LaunchFailure {
  guard offer.usage is Some(usage) &&
    offer.notice is None &&
    valid_connection(usage, offer.guided) &&
    (offer.guided || offer.providers.contains("claude")) else {
    (self.host.write)(Stdout(assist_unavailable))
    return None
  }
  let sources = offer.sources()
  let mut selection = { ..initial, provider: "claude", }
  while !self.ended {
    (self.host.write)(
      Stdout(
        "Assist setup · " + usage_label(usage) + " · What can the agent use?",
      ),
    )
    let labels = [
      if usage is Subscription {
        "Review subscription handoff"
      } else if offer.guided {
        "Review handoff"
      } else {
        "Suggest answers"
      },
      "Reset source selection",
      if selection.work == "" {
        "Describe your work (optional)"
      } else {
        "Edit your work description"
      },
    ]
    if offer.can_create() {
      labels.push("New product name (optional) · " + selection.title)
    }
    let offset = labels.length()
    for source in sources {
      let mark = if selection.sources.contains(source.id) {
        "[x] "
      } else {
        "[ ] "
      }
      labels.push(mark + source.label + "\n   " + source.detail)
    }
    let disclosure = if offer.guided {
      selection.manual_disclosure(offer)
    } else {
      selection.disclosure(offer)
    }
    (self.host.write)(
      Stdout(
        "Only selected facts and your work description go to the provider. Leave out private details.",
      ),
    )
    for candidate in disclosure.candidates {
      (self.host.write)(Stdout("· " + candidate.id + " · " + candidate.fact))
    }
    if !selection.work.is_empty() && disclosure.problem is None {
      (self.host.write)(Stdout("Your description · " + selection.work))
    }
    match
      self.choose(
        "Choose an action or toggle a source",
        labels,
        enter=if self.suggestions is Some(_) {
          "go back"
        } else {
          "continue manually"
        },
      ) {
      None => return None
      Some(0) => {
        if disclosure.problem is Some(reason) {
          (self.host.write)(Stdout(reason))
          continue
        }
        if offer.guided {
          return self.guided_setup_exchange(usage, offer, selection)
        }
        guard self.advice_request(Suggest(selection)) is Some(answer) else {
          return None
        }
        if answer.usage != Some(usage) ||
          answer.guided ||
          answer.host != offer.host {
          (self.host.write)(Stdout(assist_unavailable))
          return None
        }
        let items = answer.review(selection)
        if items.is_empty() {
          (self.host.write)(
            Stdout(
              "No suggestions from these sources. Try another source or continue manually.",
            ),
          )
          return None
        }
        return Some({
          usage,
          offer: answer,
          selection,
          items: ReadOnlyArray::from_array(items),
        })
      }
      Some(1) =>
        selection = { ..selection, sources: offer.initial_selection().sources, }
      Some(2) => {
        let work = self.ask(
          "How do you work? Describe your responsibilities. Enter clears the description.",
        )
        selection = { ..selection, work, }
      }
      Some(3) if offer.can_create() => {
        let title = self.ask(
          "New Studio product name (kept local, Enter to clear)",
        )
        selection = { ..selection, title, }
      }
      Some(index) => selection = selection.toggle(sources[index - offset].id)
    }
  }
  None
}

///|
async fn SetupSession::edit_advice(
  self : SetupSession,
  item : @app.SetupAdvice,
) -> @app.SetupAdvice? raise LaunchFailure {
  (self.host.write)(
    Stdout(item.title() + "\n" + item.detail + "\nFrom · " + item.evidence),
  )
  let options = ["Dismiss", "Decide later"]
  match item.choice {
    Owner(_, _) => options.append(["Team", "Organization"])
    Link(p, _) =>
      if self.report.associations.node(p) is Some(_) {
        options.push("Include")
      } else {
        options.append(["Whole product", "Component"])
      }
    DraftProduct(_, _) =>
      options.append(["Whole product", "Component", "Edit product name"])
    DefaultPersona(_) => options.append(["Include", "Change persona"])
    Factory(_) => options.append(["Include", "Change agent"])
    VerifiedProfile(_) | Teams(_) | Repository(_) => options.push("Include")
  }
  guard self.choose("Edit suggestion", options, enter="go back") is Some(i) else {
    return Some(item)
  }
  if i == 0 {
    return None
  }
  if i == 1 {
    return Some({ ..item, selected: false, })
  }
  let previous = match item.choice {
    Link(_, Some(c)) | DraftProduct(_, Some(c)) => c
    _ => item.previous_component
  }
  let component_name = async fn() raise LaunchFailure {
    if previous.is_empty() {
      return self.ask("Component name")
    }
    match
      self.ask(
        "Component name (Enter to keep “" + previous + "”, - to clear)",
      ) {
      "" => previous
      "-" => ""
      other => other
    }
  }
  let choice : @app.SetupChoice = match item.choice {
    Link(product, _) =>
      Link(product, if i == 3 { Some(component_name()) } else { None })
    DraftProduct(name, component) =>
      if i == 4 {
        DraftProduct(self.ask("Product name"), component)
      } else {
        DraftProduct(name, if i == 3 { Some(component_name()) } else { None })
      }
    Owner(_, current) => {
      let kind : @app.PartyKind = if i == 2 { Team } else { Organization }
      let name = self.ask(
        kind.label() + " name (Enter to keep “" + current + "”, - to clear)",
      )
      Owner(
        Some(kind),
        match name {
          "" => current
          "-" => ""
          _ => name
        },
      )
    }
    DefaultPersona(_) if i == 3 => {
      let personas = @app.setup_personas()
      guard self.choose(
          "Default persona",
          personas.map(p => p.1),
          enter="go back",
        )
        is Some(n) else {
        return Some(item)
      }
      DefaultPersona(personas[n].0)
    }
    Factory(_) if i == 3 => {
      let agents = @app.FactoryAgentId::all()
      guard self.choose(
          "Agent",
          agents.iter().map(a => a.label()).to_array(),
          enter="go back",
        )
        is Some(n) else {
        return Some(item)
      }
      Factory(agents[n])
    }
    other => other
  }
  Some(item.edit(choice))
}

///|
async fn SetupSession::review_advice(
  self : SetupSession,
  suggestions : SetupSuggestions,
) -> Bool raise LaunchFailure {
  let report = suggestions.offer.report
  let selected = match @app.review_setup_advice(report, suggestions.items) {
    Err(reason) => {
      (self.host.write)(Stdout(reason))
      return false
    }
    Ok(items) => items
  }
  (self.host.write)(Stdout("Review draft"))
  for item in selected {
    (self.host.write)(Stdout(item.preview(report)))
  }
  if suggestions.items.iter().any(a => a.choice is Owner(_, _) && !a.selected) {
    (self.host.write)(
      Stdout("Owner type left open. You can return to this later."),
    )
  }
  (self.host.write)(
    Stdout("Nothing will be saved. Account and memberships stay unchanged."),
  )
  guard self.choose("Review draft", ["Apply to draft", "Back"], enter="go back")
    is Some(0) else {
    return false
  }
  guard self.advice_request(Recheck(suggestions.offer.stamp)) is Some(fresh) &&
    fresh.usage == Some(suggestions.usage) &&
    fresh.host == suggestions.offer.host &&
    fresh.guided == suggestions.offer.guided else {
    self.suggestions = None
    return false
  }
  self.report = fresh.report
  self.draft = selected
  true
}

///|
async fn SetupSession::assist(self : SetupSession) -> Unit raise LaunchFailure {
  let mut editing = self.draft.is_empty()
  while !self.ended {
    if !editing {
      if self.draft.is_empty() {
        return
      }
      let labels = self.draft.iter().map(a => a.preview(self.report)).to_array()
      if self.suggestions is Some(_) {
        labels.push("Edit")
      }
      labels.push("Discard unsaved items")
      (self.host.write)(Stdout("Your setup draft · Unsaved items"))
      guard self.choose(
          "Open a step to review it separately",
          labels,
          enter="continue manually",
        )
        is Some(i) else {
        return
      }
      if i == labels.length() - 1 {
        self.draft = []
        self.suggestions = None
        return
      } else if i == self.draft.length() {
        editing = true
      } else {
        self.open_advice(self.draft[i])
      }
      continue
    }
    if self.suggestions is None {
      guard self.advice_request(Inspect) is Some(offer) else { return }
      self.report = offer.report
      self.suggestions = self.sources(offer, offer.initial_selection())
    }
    guard self.suggestions is Some(review) else { return }
    let selection = review.selection
    (self.host.write)(
      Stdout(
        "Review setup suggestions · " +
        @app.setup_provider_label(selection.provider) +
        (if review.offer.guided {
          " · " +
          usage_label(review.usage) +
          " · External permissions and billing unverified"
        } else {
          " · Read-only"
        }),
      ),
    )
    let labels = ["Review draft", "Sources (\{selection.sources.length()})"]
    for item in review.items {
      let mark = if item.selected { "[x] " } else { "[ ] " }
      let detail = match item.choice {
        Link(product, _) =>
          product.name +
          " · " +
          item.detail +
          (if review.offer.report.catalog.length() > 1 {
            " · " + item.evidence
          } else {
            ""
          })
        _ => item.detail
      }
      let summary = if item.selected {
        "\n   " + item.preview(review.offer.report)
      } else {
        ""
      }
      labels.push(mark + item.title() + "\n   " + detail + summary)
    }
    match
      self.choose(
        "Choose a suggestion to inspect or edit",
        labels,
        enter="continue manually",
      ) {
      None => return
      Some(0) =>
        if self.review_advice(review) {
          editing = false
        } else if self.suggestions is None {
          return
        }
      Some(1) => {
        (self.host.write)(
          Stdout(
            "Asking again replaces these suggestions. Your applied draft stays separate.",
          ),
        )
        // A previous request consumed send permission. Obtain a fresh stamp
        // before showing a new selection, even if the visible facts match.
        guard self.advice_request(Inspect) is Some(fresh) else {
          self.suggestions = None
          return
        }
        let same = fresh.report == review.offer.report &&
          fresh.readme == review.offer.readme &&
          fresh.host == review.offer.host &&
          fresh.usage == review.offer.usage &&
          fresh.guided == review.offer.guided
        if !same {
          self.suggestions = None
          (self.host.write)(
            Stdout(
              "The sources or connection changed. Select the permitted sources again.",
            ),
          )
        }
        let next = {
          ..selection,
          stamp: fresh.stamp,
          sources: if same {
            selection.sources
          } else {
            []
          },
        }
        if self.sources(fresh, next) is Some(replacement) {
          self.suggestions = Some(replacement)
        } else if self.suggestions is None {
          return
        }
      }
      Some(i) => {
        let items = review.items.iter().to_array()
        match self.edit_advice(items[i - 2]) {
          Some(row) => items[i - 2] = row
          None => ignore(items.remove(i - 2))
        }
        self.suggestions = Some({
          ..review,
          items: ReadOnlyArray::from_array(items),
        })
      }
    }
  }
}

///|
/// A guided handoff never calls Suggest or imports external prose.
async fn SetupSession::guided_setup_exchange(
  self : SetupSession,
  usage : @app.ClaudeMethod,
  offer : @app.SetupAssistOffer,
  selection : @app.SetupAssistSelection,
) -> SetupSuggestions? noraise {
  let draft = @debug.to_string(self.draft)
  let packet = @app.setup_handoff(offer, selection, draft) catch {
    _ => {
      (self.host.write)(
        Stdout(
          "Check the selected sources and remove private text before a handoff.",
        ),
      )
      return None
    }
  }
  let fresh = async fn() noraise {
    self.advice_request(Recheck(offer.stamp)) is Some(current) &&
    current.usage == Some(usage) &&
    current.guided &&
    current.host == offer.host
  }
  guard self.host.guided_response(usage, packet, fresh) is Some(response) else {
    return None
  }
  let answer = @app.setup_return(
    offer,
    selection,
    @debug.to_string(self.draft),
    response,
  ) catch {
    _ => {
      (self.host.write)(Stdout(bad_return))
      return None
    }
  }
  let items = answer.manual_review(selection)
  Some({
    offer: answer,
    selection,
    usage,
    items: ReadOnlyArray::from_array(items),
  })
}
