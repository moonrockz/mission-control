///|
#derive(Eq)
priv enum IssueField {
  Slug
  Why
  Changes
  Examples
  Questions
  Purpose
  Scope
  Producer
}

///|
fn IssueField::label(self : IssueField) -> String {
  match self {
    Slug => "Change slug"
    Why => "Why"
    Changes => "What changes"
    Examples => "Acceptance examples"
    Questions => "Open questions"
    Purpose => "Purpose"
    Scope => "Scope"
    Producer => "Producer reference"
  }
}

///|
fn issue_fields(edit : @app.IssueEdit) -> Array[(IssueField, String)] {
  match edit {
    CreateProposal(p) =>
      [
        (Slug, p.slug),
        (Why, p.why),
        (Changes, p.changes),
        (Examples, p.examples),
        (Questions, p.questions),
      ]
    Import(k) | Reconcile(k) =>
      [(Purpose, k.purpose), (Scope, k.scope), (Producer, k.producer)]
    _ => []
  }
}

///|
fn set_issue_field(
  edit : @app.IssueEdit,
  field : IssueField,
  text : String,
) -> @app.IssueEdit {
  match edit {
    CreateProposal(p) =>
      CreateProposal(
        match field {
          Slug => { ..p, slug: text, }
          Why => { ..p, why: text, }
          Changes => { ..p, changes: text, }
          Examples => { ..p, examples: text, }
          Questions => { ..p, questions: text, }
          _ => p
        },
      )
    Import(k) | Reconcile(k) => {
      let next = match field {
        Purpose => { ..k, purpose: text, }
        Scope => { ..k, scope: text, }
        Producer => { ..k, producer: text, }
        _ => k
      }
      if edit is Import(_) {
        Import(next)
      } else {
        Reconcile(next)
      }
    }
    _ => edit
  }
}

///|
fn issue_draft_text(edit : @app.IssueEdit) -> String {
  let lines = match edit {
    Import(k) | Reconcile(k) => ["Knowledge · " + k.bundle]
    _ => ["OpenSpec"]
  }
  for pair in issue_fields(edit) {
    lines.push(pair.0.label() + " · " + pair.1)
  }
  lines.join("\n")
}

///|
priv enum IssueEditorChoice {
  Field(IssueField)
  Assist(@app.IssueDecision)
  RefreshComparison
  Preview
}

///|
async fn IssueSession::edit(
  self : IssueSession,
  id : @app.WorkItemRef,
  initial : @app.IssueEdit,
  reserved~ : Bool = false,
) -> Unit raise LaunchFailure {
  let mut draft = initial
  while !self.ended {
    self.say("Unsaved draft · " + issue_draft_text(draft))
    let choices : Array[(String, IssueEditorChoice)] = issue_fields(draft)
      .filter(pair => !reserved || !(pair.0 is Slug))
      .map(pair => (pair.0.label(), Field(pair.0)))
    match draft {
      CreateProposal(_) => choices.push(("Draft with AI", Assist(Draft)))
      Import(_) => choices.push(("Check scope", Assist(Scope)))
      _ => ()
    }
    choices.push(("Preview before saving", Preview))
    if draft is (Import(_) | Reconcile(_)) {
      choices.push(("Refresh comparison", RefreshComparison))
    }
    match
      self.choose("Edit a field or review the draft", choices, enter="go back") {
      None =>
        if self.ended ||
          draft == initial ||
          self.confirm("Discard your unsaved edits?") {
          return
        }
      Some(Field(field)) => {
        let text = self.ask(field.label() + " (Enter to keep, - to clear)")
        if !text.is_empty() {
          draft = set_issue_field(
            draft,
            field,
            if text == "-" {
              ""
            } else {
              text
            },
          )
        }
      }
      Some(Assist(decision)) => draft = self.assist_draft(id, draft, decision)
      Some(RefreshComparison) => draft = self.refresh_comparison(id, draft)
      Some(Preview) => if self.save(id, draft) { return }
    }
  }
}

///|
/// Keep edits local until the user compares them with the new authorized
/// inputs. Refresh never changes the operation or its destination.
async fn IssueSession::refresh_comparison(
  self : IssueSession,
  id : @app.WorkItemRef,
  draft : @app.IssueEdit,
) -> @app.IssueEdit raise LaunchFailure {
  let current = self.request(Open(id)) catch {
    _ => {
      self.say(
        "Could not refresh the comparison. Check access. Your draft is unchanged.",
      )
      return draft
    }
  }
  guard current.rows is [row] &&
    row.work.id == Some(id) &&
    (Some(self.identity(row)) catch { _ => None }) == Some(id) &&
    !row.comparison.is_empty() &&
    row.proposal is Some(_) &&
    row.slug is Some(slug) else {
    self.say("No current comparison for this issue. Your draft is unchanged.")
    return draft
  }
  let refreshed : @app.IssueEdit = match draft {
    Import(input) if current.bundles.contains(input.bundle) &&
      (
        row.work.promotion is None ||
        row.work.promotion is Some({ complete: false, .. })
      ) => Import({ ..input, comparison: row.comparison, })
    Reconcile(input) if row.drift &&
      row.product is Some(_) &&
      row.work.promotion is Some(saved) &&
      saved.path == input.bundle + "/" + slug + ".md" =>
      Reconcile({ ..input, comparison: row.comparison, })
    _ => {
      self.say(
        "The destination or next step changed. Reopen the issue to check it.",
      )
      return draft
    }
  }
  self.details(row)
  self.say("Your unsaved edits\n" + issue_draft_text(draft))
  if self.confirm(
      "Keep these edits against the current sources and review a new preview?",
    ) {
    refreshed
  } else {
    draft
  }
}

///|
fn suggestion_field(draft : @app.IssueEdit, key : String) -> IssueField? {
  match (draft, key) {
    (CreateProposal(_), "why") => Some(Why)
    (CreateProposal(_), "changes") => Some(Changes)
    (CreateProposal(_), "examples") => Some(Examples)
    (CreateProposal(_), "questions") => Some(Questions)
    (Import(_), "purpose") => Some(Purpose)
    (Import(_), "scope") => Some(Scope)
    _ => None
  }
}

///|
async fn IssueSession::assist_draft(
  self : IssueSession,
  id : @app.WorkItemRef,
  draft : @app.IssueEdit,
  decision : @app.IssueDecision,
) -> @app.IssueEdit raise LaunchFailure {
  guard self.suggest(id, decision, draft=ToJson::to_json(draft).stringify())
    is Some(turn) else {
    return draft
  }
  let mut next = draft
  let mut question = None
  for suggestion in turn.items {
    self.say(
      "Suggestion · " +
      suggestion.field +
      "\n" +
      suggestion.text +
      "\nEvidence · " +
      suggestion.evidence,
    )
    guard suggestion_field(draft, suggestion.field) is Some(field) else {
      continue
    }
    if field is Questions {
      question = Some(suggestion.text)
    }
    let current = issue_fields(next)
      .iter()
      .find_first(pair => pair.0 == field)
      .map(pair => pair.1)
      .unwrap_or("")
    self.say("Current " + field.label() + " · " + current)
    match
      self.choose(
        "Use this suggestion?",
        [("Use", false), ("Edit and use", true)],
        enter="keep the current field",
      ) {
      Some(false) => next = set_issue_field(next, field, suggestion.text)
      Some(true) => {
        let replacement = self.ask(
          "Enter a replacement or press Enter to keep the current field",
        )
        if !replacement.is_empty() {
          next = set_issue_field(next, field, replacement)
        }
      }
      None => ()
    }
  }
  if question is Some(text) && next is CreateProposal(p) {
    let answer = self.ask(
      "Answer in your own words or press Enter to defer · " + text,
    )
    if !answer.is_empty() {
      let changes = if p.changes.is_empty() {
        answer
      } else {
        p.changes + "\n" + answer
      }
      self.say("What changes would become\n" + changes)
      if self.confirm("Include this answer in scope?") {
        next = CreateProposal({
          ..p,
          changes,
          questions: if p.questions == text {
            ""
          } else {
            p.questions
          },
        })
      }
    }
  }
  if next == draft || self.ended {
    return draft
  }
  self.say(
    "Review selected edits · Nothing has been saved\n" + issue_draft_text(next),
  )
  guard self.confirm("Apply these edits to the unsaved draft?") &&
    self.recheck(id, turn) else {
    return draft
  }
  next
}
