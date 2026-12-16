///|
async fn App::issue_edit(
  self : App,
  ws : ResolvedWorkspace,
  id : @app.WorkItemRef,
  edit : @app.IssueEdit,
  approval : String?,
) -> (String, String) raise Refusal {
  if edit is (Review(_) | MarkReady(_) | Handoff(_)) {
    return self.issue_edit_checked(ws, id, edit, approval)
  }
  match
    self.with_intent_sync_locks([ws.root], async fn() -> Result[
      (String, String),
      String,
    ] noraise {
      Ok(self.issue_edit_checked(ws, id, edit, approval)) catch {
        Refusal(reason) => Err(reason)
      }
    }) {
    Ok(Ok(value)) => value
    Err(reason) | Ok(Err(reason)) => raise Refusal(reason)
  }
}

///|
async fn App::issue_edit_checked(
  self : App,
  ws : ResolvedWorkspace,
  id : @app.WorkItemRef,
  edit : @app.IssueEdit,
  approval : String?,
) -> (String, String) raise Refusal {
  let record = self.issue_record(ws, id)
  let links = self.issue_links(ws.ws_ref)
  let row = self.issue_row(ws, record, links.get(id.to_string()))
  if approval is Some(stamp) &&
    edit is (Link(_) | CreateProposal(_)) &&
    links.get(id.to_string())
    is Some({ receipt: Some(receipt), pending: None, .. }) &&
    row.proposal is Some(text) &&
    receipt == intake_hash(ToJson::to_json((stamp, edit, text)).stringify()) {
    return ("Already linked.", stamp)
  }
  async fn perform(approved : String?) -> String raise Refusal {
    let apply = approved is Some(_)
    match edit {
      Review(_) | Handoff(_) | MarkReady(_) =>
        self.issue_review(ws, record, row, edit, apply, approved~)
      Import(input) | Reconcile(input) => {
        guard !input.comparison.is_empty() && input.comparison == row.comparison else {
          raise Refusal(
            "The proposal or Product Intent changed. Refresh and compare again.",
          )
        }
        guard links.get(id.to_string()) is Some({ pending: None, .. }) else {
          raise Refusal("Finish linking this issue first.")
        }
        self.issue_import(ws, record, row, edit, apply)
      }
      CreateProposal(_) | Link(_) =>
        self.issue_proposal(ws, record, links, edit, approved, approval)
    }
  }
  let preview = perform(None)
  let digest = intake_hash(
    ToJson::to_json((ws.ws_ref, row, edit, preview)).stringify(),
  )
  if approval is Some(stamp) {
    guard stamp == digest &&
      self.issue_workspace(ws.ws_ref, true).root.same_folder(ws.root) &&
      self.issue_current(ws, id) == row else {
      raise Refusal("This preview changed. Review the current sources again.")
    }
    return (perform(Some(preview)), digest)
  }
  (preview, digest)
}

///|
fn issue_proposal_text(input : @app.IssueProposal) -> String raise Refusal {
  guard !input.why.trim().is_empty() && !input.changes.trim().is_empty() else {
    raise Refusal("Describe why this change matters and what changes.")
  }
  for field in [input.why, input.changes, input.examples, input.questions] {
    guard field.length() <= 16384 &&
      !field.contains("\u{0}") &&
      !field.contains("\r") &&
      !field.split("\n").any(line => line.trim().has_prefix("## ")) else {
      raise Refusal("Use plain text within each proposal section.")
    }
  }
  "# Change: \{input.slug}\n\n## Why\n\n\{input.why}\n\n## What Changes\n\n\{input.changes}\n\n## Acceptance examples\n\n\{input.examples}\n\n## Open questions\n\n\{input.questions}\n"
}

///|
async fn App::save_issue_connection(
  self : App,
  link : IssueConnection,
) -> Unit raise Refusal {
  write_private(
    self.folder.file(link.filename()),
    ToJson::to_json(link).stringify(),
  ) catch {
    _ => raise Refusal("Cannot save the private link. Retry the same proposal.")
  }
}

///|
async fn App::issue_proposal(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  links : Map[String, IssueConnection],
  edit : @app.IssueEdit,
  approved : String?,
  stamp : String?,
) -> String raise Refusal {
  guard record.promotion is None && record.delivery is None else {
    raise Refusal("Continue from the existing Product Intent.")
  }
  let (name, proposed) = match edit {
    Link(slug) => (issue_slug(slug), None)
    CreateProposal(input) =>
      (issue_slug(input.slug), Some(issue_proposal_text(input)))
    _ => raise Refusal("Choose an active change or create a proposal.")
  }
  let target = ws.ws_ref
  let item = record.id
  let reservation : IssueConnection = {
    target,
    item,
    slug: name,
    receipt: None,
    pending: proposed.map(intake_hash),
  }
  let saved = links.get(item.to_string())
  guard !links.values().any(link => link.slug == name && link.item != item) &&
    (
      saved is None ||
      (
        saved is Some(link) &&
        link.slug == name &&
        link.pending == reservation.pending
      )
    ) else {
    raise Refusal(
      "This issue or change already has a link. Open the existing plan.",
    )
  }
  let folder = "openspec/changes/" + name
  let path = folder + "/proposal.md"
  guard verify_sync_workspace_target(ws.root, path) is Ok((rel, _, root)) else {
    raise Refusal("Check the OpenSpec path and permissions.")
  }
  let (origin, index) = (
    @intent.DocumentPath(folder),
    self.read_sync_link_index(),
  ) catch {
    _ => raise Refusal("Check the workspace and intent link index.")
  }
  let keys = ws.lookup_workspace_keys()
  guard !keys.is_empty() else { raise Refusal("Check the workspace identity.") }
  for key in keys {
    if index.find_by_framework_origin(
        target_workspace=key,
        framework=@intent.AdapterId::openspec(),
        origin_path=origin,
      )
      is Some(_) {
      raise Refusal("A Product Intent already owns this change.")
    }
  }
  for doc in scan_product_documents(ws.root, ownership=true) {
    if doc.link is Some(link) &&
      keys.contains(link.target_workspace()) &&
      link.framework() == @intent.AdapterId::openspec() &&
      link.origin_path() == origin {
      raise Refusal(
        "An existing Product Intent points to this change. Repair the link index first.",
      )
    }
  }
  let existing = match read_contained_markdown(ws.root, path) {
    Ok(value) => value
    Err(reason) => raise Refusal(reason)
  }
  let text = match proposed {
    Some(text) => {
      if saved is None {
        let location = ws.root.child("openspec").child("changes").child(name)
        let occupied = try {
          ignore(@fs.kind(location.to_string(), follow_symlink=false))
          true
        } catch {
          err => !is_missing(err)
        }
        guard !occupied else {
          raise Refusal(
            "A change already uses this name. Link it or choose another name.",
          )
        }
      }
      guard existing is None ||
        (
          existing is Some((_, current, _)) &&
          current == text &&
          saved is Some(_)
        ) else {
        raise Refusal("A different proposal occupies this path.")
      }
      text
    }
    None => {
      guard existing is Some((_, text, _)) && !text.trim().is_empty() else {
        raise Refusal("Choose an accessible proposal.")
      }
      text
    }
  }
  guard @intent.extract_portable_intent_uris(text).is_empty() else {
    raise Refusal("Check the existing Product Intent link first.")
  }
  let rendered = path + "\n\n" + text
  guard approved is Some(expected) else { return rendered }
  guard expected == rendered else {
    raise Refusal(
      "The selected proposal changed. Review the current file again.",
    )
  }
  if proposed is Some(_) && existing is None {
    self.save_issue_connection(reservation)
    if ensure_sync_parent_dirs(ws.root, rel, root) is Err(reason) {
      raise Refusal(reason)
    }
    if write_new_product_file_exclusive(ws.root, rel, root, @utf8.encode(text))
      is Err((_, reason)) {
      raise Refusal(reason)
    }
  }
  guard read_contained_markdown(ws.root, path) is Ok(Some((_, actual, _))) &&
    actual == text else {
    raise Refusal("The proposal changed. Review it again.")
  }
  guard stamp is Some(token) else {
    raise Refusal("Review this proposal first.")
  }
  let receipt = intake_hash(ToJson::to_json((token, edit, text)).stringify())
  self.save_issue_connection({
    ..reservation,
    pending: None,
    receipt: Some(receipt),
  })
  "Linked " + name + "."
}
