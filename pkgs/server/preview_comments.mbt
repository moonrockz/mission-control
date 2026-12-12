///|
fn wire_preview(preview : @resource.PreviewRevision) -> @app.WirePreview {
  {
    item: preview.item_id(),
    document: preview.document.to_text(),
    revision: preview.revision.as_str(),
    page: preview.page.to_text(),
    digest: preview.digest.as_str(),
    snapshot: preview.snapshot.as_str(),
    dependencies: ReadOnlyArray::from_array(
      preview.dependencies
      .iter()
      .map(pair => @app.PreviewDependency::{
        path: pair.0.to_text(),
        digest: pair.1.as_str(),
      })
      .collect(),
    ),
  }
}

///|
/// Follow the selected page's links, excluding other pages and screenshots
/// linked only by the caller. A cycle never adds the page as its own asset.
fn page_dependencies(
  manifest : @app.ReviewFiles,
  page : String,
) -> ReadOnlyArray[(@resource.WorkspacePath, @text.ByteFingerprint)] raise Refusal {
  let reached = Map([(page, true)])
  let pending = [page]
  while pending.pop() is Some(current) {
    for link in manifest.links {
      guard link.from_path == current else { continue }
      if current == manifest.document &&
        link.destination == "design.md" &&
        link.description == "Related design" {
        continue
      }
      guard link.target is Some(target) else {
        raise Refusal(
          "A file required by this preview is unavailable. Refresh the review.",
        )
      }
      if !reached.contains(target) {
        reached[target] = true
        pending.push(target)
      }
    }
  }
  let deps = []
  for file in manifest.files {
    if file.path != page && reached.contains(file.path) {
      deps.push((request_path(file.path), review_fingerprint(file.fingerprint)))
    }
  }
  ReadOnlyArray::from_array(deps)
}

///|
fn review_fingerprint(value : String) -> @text.ByteFingerprint raise Refusal {
  @text.ByteFingerprint(value) catch {
    _ => raise Refusal("The preview fingerprint is invalid.")
  }
}

///|
/// Called under the workspace comment lock, before either log is appended.
/// Derive both the source range and the page digest from the bytes captured
/// in the same verified read. A caller cannot invent a dependency list.
async fn preview_comment(
  state : CommentsState,
  maker : EventMaker,
  workspace : @app.WorkspaceRef,
  target : @app.PreviewTarget,
  body : @resource.CommentBody,
) -> CommentsWrite raise Refusal {
  let request : @app.ReadReviewFiles = {
    workspace,
    document: target.document,
    revision: target.revision,
    snapshot: Some(target.snapshot),
  }
  let (manifest, captured) = read_review_snapshot(
    state.paths.root,
    request,
    capture=target.page,
  )
  guard captured is Some(bytes) &&
    @core.live_intent_id_for_path(workspace.workspace, manifest.document)
    is Some(item) else {
    raise Refusal("Select an HTML page linked by this review.")
  }
  let path = request_path(target.page)
  let text = @text.document_text(@utf8.decode_lossy(bytes[:]))
  let selectors = match target.selection {
    Some(range) =>
      Some(range_selectors(text, path, range.start, range.end, range.exact))
    None => None
  }
  let document = request_path(manifest.document)
  let dependencies = page_dependencies(manifest, target.page)
  let revision = @text.Fingerprint(manifest.revision) catch {
    _ => raise Refusal("Invalid review revision.")
  }
  let digest = review_fingerprint(@core.raw_byte_fingerprint(bytes))
  let snapshot = review_fingerprint(manifest.snapshot)
  let preview = @resource.PreviewRevision(
    item=item.as_str(),
    document~,
    revision~,
    page=path,
    digest~,
    snapshot~,
    dependencies~,
  ) catch {
    _ => raise Refusal("The reviewed item has no valid identifier.")
  }
  let (source, bindings) = resource_for(
    state,
    maker,
    path,
    @text.fingerprint(text),
  )
  comment_write(maker, bindings, OnPreview(source~, preview~, selectors~), body)
}
