///|
priv struct PendingReviewLink {
  owner : @core.AuthoringRelPath
  link : @okf.Link
  depth : Int32
}

///|
let max_review_links = 256

///|
let max_review_files = 64

///|
let max_review_depth = 8

///|
let max_review_bytes = 4_194_304

///|
/// Pin live packet references at the read boundary, outside the cached
/// analysis. A refresh sees asset-only changes without rescoring an item.
/// A failed read keeps the text available with no attachment capability.
async fn exec_review_packet(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceRef,
  root : @core.FolderPath,
) -> @app.WorkspaceIntent raise Refusal {
  let intent = exec_list_workspace_intent(rt, workspace.workspace, root)
  let items = []
  for item in intent.items {
    let docs = []
    for doc in item.packet.documents {
      guard doc.review is Some(review) &&
        @core.live_openspec_change_role(doc.path) is Some(_) else {
        docs.push(doc)
        continue
      }
      let request : @app.ReadReviewFiles = {
        workspace,
        document: doc.path,
        revision: review.revision,
        snapshot: None,
      }
      let snapshot = Some(read_review_snapshot(root, request).0.snapshot) catch {
        Refusal(_) => None
      }
      docs.push({ ..doc, review: Some({ ..review, snapshot, }), })
    }
    items.push({
      ..item,
      packet: { documents: ReadOnlyArray::from_array(docs), },
    })
  }
  { ..intent, items: ReadOnlyArray::from_array(items), }
}

///|
/// Inspect the path again for each read. The same portable checks apply
/// to a packet document and to each of its local dependencies.
async fn review_bytes(
  root : @core.FolderPath,
  path : @core.AuthoringRelPath,
  remaining : Int32,
) -> Bytes? noraise {
  guard verify_product_target_confined(root, path) is Ok((absolute, _)) else {
    return None
  }
  let target = @core.FolderPath(absolute, root.platform()) catch {
    _ => return None
  }
  read_raw_file_bytes_capped(target, remaining.to_int64())
}

///|
fn review_document_links(
  owner : @core.AuthoringRelPath,
  text : String,
) -> Array[@okf.Link] raise Refusal {
  let path = owner.as_str()
  if path.has_suffix("/design.html") {
    return @core.page_asset_links(text)
  }
  @okf.Document(@okf.BundlePath(path), @okf.StorePath(path), text)
  .linked_files()
  .filter(link => {
    let raw = link.path_part()
    !raw.is_empty() &&
    !raw.has_suffix(".md") &&
    link.kind is (Relative | BundleRooted)
  }) catch {
    _ => raise Refusal("The review document path is invalid.")
  }
}

///|
fn review_link_reply(
  pending : PendingReviewLink,
  target? : String,
  problem? : String,
) -> @app.ReviewLink {
  {
    from_path: pending.owner.as_str(),
    destination: pending.link.destination,
    description: pending.link.text,
    target,
    problem,
  }
}

///|
/// Rebuild the manifest for each read. The caller cannot choose a dependent
/// path. An earlier snapshot is usable only while all its inputs still match.
async fn read_review_snapshot(
  root : @core.FolderPath,
  request : @app.ReadReviewFiles,
  capture? : String,
) -> (@app.ReviewFiles, Bytes?) raise Refusal {
  let document = request.document
  guard @core.live_openspec_change_role(document)
    is Some((slug, Proposal | Design)) else {
    raise Refusal("Select a live proposal or design.")
  }
  let owner = @core.AuthoringRelPath(document, Windows) catch {
    _ => raise Refusal("The review document path is invalid.")
  }
  guard review_bytes(root, owner, 1_048_576) is Some(raw) else {
    raise Refusal("The review document is unavailable or exceeds 1 MiB.")
  }
  let text = @utf8.decode_lossy(raw[:])
  let mut captured = if capture == Some(document) &&
    document.has_suffix("/design.html") {
    Some(raw)
  } else {
    None
  }
  let revision = @text.fingerprint(@text.document_text(text)).as_str()
  guard revision == request.revision else {
    raise Refusal("The document changed. Refresh the review.")
  }
  let queue : Array[PendingReviewLink] = []
  let links : Array[@app.ReviewLink] = []
  let files : Array[@app.ReviewFile] = []
  let visited : Map[String, Bool] = Map([(document, true)])
  let mut remaining = max_review_bytes - raw.length()
  fn enqueue(
    source : @core.AuthoringRelPath,
    refs : Array[@okf.Link],
    depth : Int32,
  ) {
    for link in refs {
      let pending : PendingReviewLink = { owner: source, link, depth, }
      if queue.length() >= max_review_links {
        links.push(
          review_link_reply(pending, problem="The review link limit is 256."),
        )
        break
      }
      queue.push(pending)
    }
  }
  let refs = review_document_links(owner, text)
  if document.has_suffix("/design.md") || document.has_suffix("/design.html") {
    let other = if document.has_suffix(".md") {
      "design.html"
    } else {
      "design.md"
    }
    let related = @okf.Link("Related design", other)
    if @core.review_file(owner, related) is Ok(candidate) &&
      verify_product_target_confined(root, candidate.path) is Ok((absolute, _)) &&
      (@fs.exists(absolute) catch { _ => false }) {
      let config = @core.AuthoringRelPath(
        "openspec/changes/\{slug}/.openspec.yaml",
        Windows,
      ) catch {
        _ => raise Refusal("Invalid change metadata path.")
      }
      let metadata = match review_bytes(root, config, 1_048_576) {
        Some(bytes) => @utf8.decode_lossy(bytes[:])
        None => ""
      }
      let selection = @core.DesignSelection(
        [
          (document, text),
          (candidate.path.as_str(), ""),
          (config.as_str(), metadata),
        ].iter(),
      )
      if selection.is_related(document) {
        raise Refusal("The selected design changed. Refresh the review.")
      }
      enqueue(owner, [related], 1)
    }
  }
  enqueue(owner, refs, 1)
  let mut i = 0
  while i < queue.length() {
    let next = queue[i]
    i += 1
    let file = match @core.review_file(next.owner, next.link) {
      Err(reason) => {
        let problem = match reason {
          OutsideChange => "The link is outside this change."
          Unsupported => "This file type is unavailable in Review."
        }
        links.push(review_link_reply(next, problem~))
        continue
      }
      Ok(value) => value
    }
    let target = file.path.as_str()
    if visited.contains(target) {
      links.push(review_link_reply(next, target~))
      continue
    }
    if next.depth > max_review_depth || files.length() >= max_review_files {
      links.push(
        review_link_reply(
          next,
          problem="The review depth or file count limit was reached.",
        ),
      )
      continue
    }
    guard review_bytes(root, file.path, remaining) is Some(bytes) else {
      links.push(
        review_link_reply(
          next,
          problem="File unavailable or outside the 4 MiB review limit.",
        ),
      )
      continue
    }
    visited[target] = true
    remaining -= bytes.length()
    let fingerprint = @core.raw_byte_fingerprint(bytes)
    if capture == Some(target) && file.format is Html && next.owner == owner {
      captured = Some(bytes)
    }
    links.push(review_link_reply(next, target~))
    files.push({
      path: target,
      media_type: file.format.media_type(),
      fingerprint,
      content: if capture is None && request.snapshot is Some(_) {
        Some(@base64.encode(bytes[:]))
      } else {
        None
      },
    })
    if file.format is (Html | Style | Svg) {
      enqueue(
        file.path,
        @core.page_asset_links(@utf8.decode_lossy(bytes[:])),
        next.depth + 1,
      )
    }
  }
  let snapshot = @core.review_snapshot_id(owner, raw, files[:])
  if request.snapshot is Some(expected) && snapshot != expected {
    raise Refusal(
      "A review file changed. Refresh the document to load the new revision.",
    )
  }
  (
    {
      document,
      revision,
      snapshot,
      files: ReadOnlyArray::from_array(files),
      links: ReadOnlyArray::from_array(links),
    },
    captured,
  )
}

///|
async fn App::read_review_files(
  self : App,
  request : @app.ReadReviewFiles,
) -> @app.ReviewFiles raise Refusal {
  read_review_snapshot(self.resolve_workspace_root(request.workspace), request).0
}
