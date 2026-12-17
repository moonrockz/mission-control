///|
/// A review belongs to one local snapshot. A changed input retires its rows.
#derive(Eq, Debug)
pub struct SetupReview {
  offer : @app.SetupAssistOffer
  input : @app.SetupAssistSelection
  rows : ReadOnlyArray[@app.SetupAdvice]
  sent : Bool
  prior : ReadOnlyArray[@app.SetupAdvice]
}

///|
/// A pending request has no transition to a save or to a checkout write.
#derive(Eq, Debug)
pub(all) enum SetupPanel {
  Closed
  Inspecting(@app.SetupAssistSelection?)
  Unavailable(@app.SetupAssistSelection?)
  Sources(SetupReview)
  Preparing(SetupReview)
  External(SetupReview, String, String)
  Returning(SetupReview, String, String)
  Asking(SetupReview)
  Suggestions(SetupReview)
  Preview(SetupReview)
  Checking(SetupReview)
  Applied(SetupReview)
  Manual(SetupReview)
}

///|
/// The manual wizard stays mounted in state when the panel takes its place.
pub fn SetupPanel::visible(self : SetupPanel) -> Bool {
  !(self is (Closed | Manual(_)))
}

///|
/// Opening Settings revokes consent, including any outstanding provider turn.
/// Keep only the selection for the fresh local review on return.
fn SetupPanel::restart(self : SetupPanel) -> SetupPanel {
  match self {
    Sources(review)
    | Preparing(review)
    | External(review, _, _)
    | Returning(review, _, _)
    | Asking(review)
    | Suggestions(review)
    | Checking(review)
    | Preview(review)
    | Applied(review) => Inspecting(Some(review.input))
    Unavailable(previous) => Inspecting(previous)
    _ => self
  }
}

///|
/// An action on the assisted path. Inputs change one field at a time.
#derive(Eq, Debug)
pub(all) enum SetupAssistEvent {
  Open
  Source(String)
  Provider(String)
  Work(String)
  Title(String)
  Ask
  Preferences
  Response(String)
  ReadReturn
  ShowSources
  Include(Int32)
  Change(Int32, @app.SetupChoice)
  Dismiss(Int32)
  ReviewDraft
  Apply
  Back
  Continue
  Editor(SetupStep)
  Reply(Int32, Result[@app.SetupAssistOffer, String])
}

///|
/// Resolve a checked recommendation to an existing editor.
pub fn advice_step(advice : @app.SetupAdvice) -> SetupStep {
  match advice.choice {
    Link(_, _) | DraftProduct(_, _) => Catalog
    Owner(_, _) => People
    Repository(_) => Repository
    DefaultPersona(_) => Role
    Factory(_) => Factory
    VerifiedProfile(_) => Profile
    Teams(_) => Teams
  }
}

///|
/// Manual entries, including clears, take precedence over the entire proposal
/// for that editor. For example, a component cannot move to a different product.
fn Setup::has_edits(self : Setup, page : SetupStep) -> Bool {
  self.edits.iter().any(entry => entry.0 == page)
}

///|
fn Setup::remember_step(self : Setup) -> Setup {
  guard self.screen is Some(page) &&
    !(page is (Profile | ReviewSetup)) &&
    !self.account_view else {
    return self
  }
  let edits = self.edits.filter(entry => entry.0 != page)
  {
    ..self,
    edits: ReadOnlyArray::from_array([..edits, (page, self.draft)]),
    staged: self.staged.filter(row => advice_step(row) != page),
    panel: Closed,
  }
}

///|
/// Do not restore any preview approval after changing steps. Always make a
/// fresh preview from the current inputs before a save that can write files.
fn Setup::restore_step(
  self : Setup,
  page : SetupStep,
  base : SetupDraft,
) -> SetupDraft {
  if self.edits.iter().find_first(entry => entry.0 == page) is Some((_, draft)) {
    if page is Catalog {
      return { ..draft, association: draft.association.unreviewed(), }
    }
    return draft
  }
  guard self.report is Some(report) else { return base }
  let mut draft = if page is Catalog {
    { ..base, association: AssociationDraft::saved(report), }
  } else {
    base
  }
  for row in self.staged {
    guard advice_step(row) == page else { continue }
    match row.choice {
      Link(product, _) => {
        let a = draft.association.with_item(product)
        let kind = report.associations
          .node(product)
          .map(n => n.kind)
          .unwrap_or(Product)
        draft = { ..draft, association: { ..a, kind, page: ChooseLinks, }, }
      }
      DraftProduct(product, _) =>
        draft = {
          ..draft,
          product,
          association: {
            ..draft.association,
            kind: Product,
            page: CreateDocument,
          },
        }
      Owner(Some(kind), name) => {
        let matches = row.matching_parties(report)
        draft = match matches.length() {
          0 => { ..draft, name, kind, phase: Create, }
          1 =>
            {
              ..draft,
              kind: matches[0].kind,
              selected: Some(matches[0]),
              phase: Inspect,
            }
          _ => { ..draft, search: name, phase: Find, }
        }
      }
      DefaultPersona(key) =>
        if HomePersona::all().iter().find_first(p => p.key() == key)
          is Some(role) {
          draft = { ..draft, role, }
        }
      Repository(path) => draft = { ..draft, path, }
      Factory(agent) => draft = { ..draft, factory_agents: [agent], }
      // Profile and My teams focus a review. They never verify or toggle.
      Teams(_) | VerifiedProfile(_) | Owner(None, _) => ()
    }
  }
  draft
}

///|
fn Setup::forget_step(self : Setup, page : SetupStep) -> Setup {
  {
    ..self,
    panel: Closed,
    edits: self.edits.filter(entry => entry.0 != page),
    staged: self.staged.filter(row => advice_step(row) != page),
  }
}

///|
fn Setup::end_assist(self : Setup) -> Setup {
  { ..self, panel: Closed, edits: [], staged: [], }
}

///|
fn Model::setup_panel(
  self : Model,
  panel : SetupPanel,
  problem? : String,
  focus~ : Bool = true,
) -> (Model, Array[Effect]) {
  (
    { ..self, setup: { ..self.setup, panel, problem, }, },
    if focus {
      [Focus(LiveItemTrigger("mc-setup-heading"))]
    } else {
      []
    },
  )
}

///|
fn Model::ask_setup(
  self : Model,
  panel : SetupPanel,
  action : @app.SetupAssistAction,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard s.report is Some(report) else { return (self, []) }
  let epoch = s.epoch + 1
  (
    { ..self, setup: { ..s, epoch, panel, problem: None, }, },
    [
      Call(
        AssistSetup(epoch, {
          project: report.project.map(p => p.id),
          workspace: report.workspace.map(w => w.id),
          action,
        }),
      ),
      Focus(LiveItemTrigger("mc-setup-heading")),
    ],
  )
}

///|
fn Setup::draft_binding(self : Setup) -> String {
  @debug.to_string((self.draft, self.edits, self.staged))
}

///|
fn Model::setup_assist_reply(
  self : Model,
  epoch : Int32,
  reply : Result[@app.SetupAssistOffer, String],
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard epoch == s.epoch &&
    s.panel
    is (Inspecting(_)
    | Asking(_)
    | Checking(_)
    | Preparing(_)
    | Returning(_, _, _)) &&
    self.settings is Closed &&
    self.strip is Home &&
    self.home_view is Setup &&
    self.repository is None &&
    s.report is Some(report) else {
    return (self, [])
  }
  // Preserve the user's local inputs, never an old offer or consent.
  let retry : SetupPanel = match s.panel.restart() {
    Inspecting(previous) => Unavailable(previous)
    _ => Unavailable(None)
  }
  guard reply is Ok(offer) else {
    let message = match reply {
      Err(reason) =>
        @app.safe_assist_failure(reason).unwrap_or(
          "The sources or connection may have changed. Check Claude Code settings and review the sources again.",
        )
      _ => ""
    }
    return self.setup_panel(retry, problem=message)
  }
  let current = offer.report
  if current.project.map(p => p.id) != report.project.map(p => p.id) ||
    current.workspace.map(w => w.id) != report.workspace.map(w => w.id) ||
    current.data != report.data ||
    current.catalog != report.catalog ||
    current.associations != report.associations ||
    current.overviews != report.overviews ||
    current.repo_setup != report.repo_setup {
    return self.setup_panel(
      retry,
      problem="Setup changed. Reopen setup to check your answers.",
    )
  }
  match s.panel {
    Inspecting(previous) => {
      let initial = offer.initial_selection()
      let input = if previous is Some(old) {
        let available = offer.sources()
        {
          ..initial,
          title: old.title,
          work: old.work,
          sources: old.sources.filter(id => {
            available.iter().any(s => s.id == id)
          }),
        }
      } else {
        initial
      }
      self.setup_panel(
        Sources({
          offer,
          input: if offer.guided {
            { ..input, provider: "claude", }
          } else {
            input
          },
          rows: [],
          sent: false,
          prior: s.staged,
        }),
      )
    }
    Asking(review)
    | Checking(review)
    | Preparing(review)
    | Returning(review, _, _) => {
      if review.input.stamp != offer.stamp ||
        review.offer.usage != offer.usage ||
        review.offer.host != offer.host ||
        review.offer.guided != offer.guided ||
        (s.panel is Checking(_) && offer.notice is Some(_)) {
        return self.setup_panel(
          retry,
          problem="The sources changed. Check them again.",
        )
      }
      if s.panel is Preparing(_) {
        guard offer.guided && offer.notice is None else {
          return self.setup_panel(
            retry,
            problem="Check your Claude Code connection.",
          )
        }
        let packet = @app.setup_handoff(
          review.offer,
          review.input,
          s.draft_binding(),
        ) catch {
          _ =>
            return self.setup_panel(
              retry,
              problem="Review the selected sources again.",
            )
        }
        return self.setup_panel(External(review, packet, ""))
      }
      if s.panel is (Asking(_) | Returning(_, _, _)) {
        let resolved = if s.panel is Returning(_, packet, response) {
          guard offer.guided && offer.notice is None else {
            return self.setup_panel(
              retry,
              problem="Check your Claude Code connection.",
            )
          }
          @app.setup_return(
            review.offer,
            review.input,
            s.draft_binding(),
            response,
          ) catch {
            _ =>
              return self.setup_panel(
                External(review, packet, response),
                problem="Check the complete JSON, request and selected references.",
              )
          }
        } else {
          offer
        }
        let selected = if resolved.guided {
          resolved.manual_review(review.input)
        } else {
          resolved.review(review.input)
        }
        let rows = selected.filter(row => {
          !s.has_edits(advice_step(row)) &&
          !review.prior.iter().any(old => old.step() == row.step())
        })
        return self.setup_panel(
          Suggestions({
            ..review,
            offer: resolved,
            sent: !resolved.guided,
            rows: ReadOnlyArray::from_array(rows),
          }),
        )
      }
      guard @app.review_setup_advice(report, review.rows) is Ok(staged) &&
        !staged.iter().any(row => s.has_edits(advice_step(row))) else {
        return self.setup_panel(
          Suggestions(review),
          problem="Check your choices again.",
        )
      }
      let next = {
        ..self,
        setup: {
          ..s,
          staged: ReadOnlyArray::from_array([..staged, ..review.prior]),
        },
      }
      next.setup_panel(Applied(review))
    }
    _ => (self, [])
  }
}

///|
fn Model::assist_event(
  self : Model,
  event : SetupAssistEvent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard !s.pending &&
    !s.account_view &&
    !s.draft.github.active() &&
    self.strip is Home &&
    self.home_view is Setup &&
    self.repository is None &&
    self.demo_project() is None &&
    s.report is Some(report) else {
    return (self, [])
  }
  match (s.panel, event) {
    (_, Preferences) => step_alone(self, OpenSettingsTab(ClaudeCode))
    (_, Reply(epoch, reply)) => self.setup_assist_reply(epoch, reply)
    (Unavailable(previous), Open) =>
      self.ask_setup(Inspecting(previous), Inspect)
    (Manual(review), Open) =>
      self.ask_setup(Inspecting(Some(review.input)), Inspect)
    (Closed, Open) => self.ask_setup(Inspecting(None), Inspect)
    (Sources(review), Source(_) | Work(_) | Title(_) | Provider(_)) => {
      let input = review.input
      let input = match event {
        Source(id) => input.toggle(id)
        Work(work) => { ..input, work, }
        Title(title) => { ..input, title, }
        Provider(provider) => { ..input, provider, }
        _ => input
      }
      self.setup_panel(Sources({ ..review, input, rows: [], }), focus=false)
    }
    (Sources(review), Ask) if review.sent =>
      self.ask_setup(Inspecting(Some(review.input)), Inspect)
    (Sources(review), Ask) if review.offer.usage
      is Some(Subscription | ExistingConnection) &&
      review.offer.guided &&
      review.offer.notice is None &&
      review.input.manual_disclosure(review.offer).problem is None =>
      self.ask_setup(Preparing(review), Recheck(review.offer.stamp))
    (External(review, packet, _), Response(text)) =>
      self.setup_panel(External(review, packet, text), focus=false)
    (External(review, packet, text), ReadReturn) =>
      self.ask_setup(
        Returning(review, packet, text),
        Recheck(review.offer.stamp),
      )
    (Preparing(review) | External(review, _, _) | Returning(review, _, _), Back) =>
      self.setup_panel(Sources(review))
    (External(_, _, _), Continue) => self.setup_panel(Closed)
    (Sources(review), Ask) if review.offer.usage
      is Some(ApiKey | ExistingConnection) &&
      !review.offer.guided &&
      review.offer.notice is None &&
      review.input.problem(review.offer) is None =>
      self.ask_setup(Asking(review), Suggest(review.input))
    (Suggestions(review), ShowSources) => self.setup_panel(Sources(review))
    (Suggestions(review), Include(index) | Change(index, _) | Dismiss(index)) => {
      guard review.rows.get(index) is Some(row) else { return (self, []) }
      let rows = review.rows.iter().to_array()
      match event {
        Dismiss(_) => ignore(rows.remove(index))
        Include(_) => rows[index] = { ..row, selected: !row.selected, }
        Change(_, choice) => rows[index] = row.edit(choice)
        _ => ()
      }
      self.setup_panel(
        Suggestions({ ..review, rows: ReadOnlyArray::from_array(rows), }),
        focus=event is Dismiss(_),
      )
    }
    (Suggestions(review), ReviewDraft) if @app.review_setup_advice(
        report,
        review.rows,
      )
      is Ok(_) => self.setup_panel(Preview(review))
    (Preview(review), Apply) if @app.review_setup_advice(report, review.rows)
      is Ok(_) => self.ask_setup(Checking(review), Recheck(review.offer.stamp))
    (Preview(review) | Manual(review) | Applied(review), Back) =>
      self.setup_panel(Suggestions(review))
    (Checking(review), Back) => self.setup_panel(Preview(review))
    (Asking(review), Back) =>
      self.setup_panel(
        Unavailable(Some(review.input)),
        problem="Request cancelled. Check the sources before trying again.",
      )
    (Sources(review), Continue) if !review.rows.is_empty() =>
      self.setup_panel(Manual(review))
    (Sources(review), Back) if !review.rows.is_empty() =>
      self.setup_panel(Suggestions(review))
    (Suggestions(review), Continue | Back) => self.setup_panel(Manual(review))
    (Applied(_), Editor(page)) if s.staged
      .iter()
      .any(row => advice_step(row) == page) =>
      { ..self, setup: { ..s, panel: Closed, }, }.setup_event(Go(page))
    (Applied(_), Continue) if s.staged.get(0) is Some(row) =>
      self.assist_event(Editor(advice_step(row)))
    (Sources(_) | Inspecting(_) | Unavailable(_), Continue | Back) =>
      self.setup_panel(Closed)
    _ => (self, [])
  }
}
