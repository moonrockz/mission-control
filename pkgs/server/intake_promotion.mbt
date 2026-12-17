///|
/// Keep the approved inputs even if a later observation renames the repository.
#derive(ToJson, FromJson)
priv struct Reservation[S] {
  input : @app.PromoteItem
  discovery : @app.RecordLedgerDiscoveryRequest
  uri : String
  observation : S
  draft : String
  view : @app.PromotionView
}

///|
async fn App::work_detail(
  self : App,
  record : Tracked,
  ws : ResolvedWorkspace,
) -> @app.WorkView noraise {
  let view = record.view()
  guard view.promotion is Some(p) else { return view }
  let revision = match
    self.show_ledger_discovery({
      project: ws.ws_ref.project,
      discovery_id: p.discovery,
    }) {
    Ready(detail~) =>
      detail.revisions
      .get(detail.revisions.length() - 1)
      .map(r => r.revision.to_int())
    _ => None
  }
  let delivery = match record.delivery {
    Some(d) if d.published => Some(read_factory_evidence(ws.root, d.view()))
    _ => view.delivery
  }
  { ..view, promotion: Some({ ..p, current_revision: revision, }), delivery, }
}

///|
async fn App::lookup_work(
  self : App,
  target : @app.WorkspaceRef,
  id : @app.WorkItemRef,
) -> Result[Tracked, String] noraise {
  try {
    self.check_work_store()
    guard self.read_work(target, tracked_name(target, id)) is Some(record) &&
      record.id == id else {
      return Err("Unknown work item in this workspace.")
    }
    Ok(record)
  } catch {
    _ => Err("Cannot read private work records.")
  }
}

///|
fn draft_plan(
  ws : ResolvedWorkspace,
  record : Tracked,
  input : @app.PromoteItem,
  scope? : String,
) -> Result[Reservation[@app.WorkSource], String] {
  let title = match input.title {
    Some(t) => t
    None if record.source is Actions(_) =>
      return Err(
        "Use --title to describe the product request for this failed attempt.",
      )
    None =>
      @app.WireDiscoveryTitle(record.source.title()) catch {
        _ =>
          return Err(
            "Review a shorter discovery title with --title (up to 160 characters).",
          )
      }
  }
  ignore(
    @intent.IntentKey(input.slug) catch {
      _ => return Err("Use a lowercase, hyphenated intent ID for --slug.")
    },
  )
  let slug = @core.validate_sync_slug(input.slug, ws.root.platform()) catch {
    err => return Err(err.message())
  }
  let path = match @core.join_bundle_and_doc_rel(input.bundle, slug + ".md") {
    Ok(rel) => rel.as_str()
    Err(reason) => return Err(reason)
  }
  let discovery_id = @app.WireDiscoveryId(
    (match record.source {
      Issue(_) => "issue-"
      Discussion(_) => "discussion-"
      Actions(_) => "actions-"
    }) +
    intake_hash(record.id.to_string())[:32].to_owned(),
  ) catch {
    _ => return Err("Invalid discovery identity.")
  }
  let source_ref = @app.WireSourceRef(record.source.url()) catch {
    _ => return Err("Invalid source URL.")
  }
  let discovery : @app.RecordLedgerDiscoveryRequest = {
    project: ws.ws_ref.project,
    discovery_id,
    title,
    producer: input.producer,
    source_ref,
    rationale: input.rationale,
  }
  let quoted = Json::string(title.to_string()).stringify()
  let purpose = input.rationale.to_string() +
    scope.map(text => "\n\n## Scope\n\n" + text).unwrap_or("")
  let source_text = match record.source {
    Actions(a) => "<\{a.url}>\n\nCommit \{a.head_sha}"
    _ => "<\{record.source.url()}>"
  }
  let draft =
    $|---
    $|type: Product Intent
    $|id: \{slug}
    $|title: \{quoted}
    $|status: Draft
    $|---
    $|
    $|## Purpose
    $|
    $|\{purpose}
    $|
    $|## Source
    $|
    $|\{source_text}
    $|
  let uri = try {
    let doc = @intent.parse_product_intent_document(
      path=@intent.DocumentPath(path),
      raw_text=draft,
      default_product_urn=default_product_urn_for(ws),
      exact_digest=@intent.ExactByteDigest::of_bytes(@utf8.encode(draft)),
    )
    guard doc.status() is Draft && doc.intent_id().as_str() == slug else {
      return Err("Invalid Draft.")
    }
    @intent.PortableIntentUri::build(
      product_urn=doc.product_urn(),
      intent_id=doc.intent_id(),
      path=doc.path(),
    ).as_str()
  } catch {
    _ => return Err("Invalid intent title or path.")
  }
  let digest = approval_digest(ws.ws_ref, input, uri, discovery, draft, path)
  Ok({
    input,
    observation: record.source,
    uri,
    discovery,
    draft,
    view: {
      discovery: discovery_id,
      path,
      digest,
      preview: None,
      complete: false,
      current_revision: None,
    },
  })
}

///|
async fn App::ensure_discovery(
  self : App,
  req : @app.RecordLedgerDiscoveryRequest,
) -> Result[Unit, String] noraise {
  let existing = self.show_ledger_discovery({
    project: req.project,
    discovery_id: req.discovery_id,
  })
  let reply = if existing is NotFound(..) {
    self.record_ledger_discovery(req)
  } else {
    existing
  }
  check_reserved_discovery(req, reply)
}

///|
fn check_reserved_discovery(
  req : @app.RecordLedgerDiscoveryRequest,
  reply : @app.LedgerDiscoveryReply,
) -> Result[Unit, String] {
  match reply {
    Ready(detail~) if detail.title == req.title &&
      detail.producer == req.producer &&
      detail.source_ref == req.source_ref &&
      detail.rationale == req.rationale &&
      detail.lifecycle is Active => Ok(())
    Refused(reason~, ..) => Err(reason)
    _ => Err("Reserved discovery conflicts with the ledger.")
  }
}

///|
async fn App::promote_work(
  self : App,
  ws : ResolvedWorkspace,
  input : @app.PromoteItem,
  approval : String?,
) -> @app.WorkReply noraise {
  if self.authorize_sync_workspace(ws, Write) is Denied(reason~, ..) {
    return Refused(reason)
  }
  let result = self.with_intent_sync_locks([ws.root], async fn() -> @app.WorkReply noraise {
    let record = match self.lookup_work(ws.ws_ref, input.item) {
      Ok(item) => item
      Err(reason) => return Refused(reason)
    }
    if self.has_issue_reservation(ws.ws_ref, input.item) {
      return Refused(
        "Open the linked issue plan to continue without creating a second copy.",
      )
    }
    let plan = match record.promotion {
      Some(saved) if saved.input == input => {
        guard draft_plan(ws, { ..record, source: saved.observation, }, input)
          is Ok(original) &&
          original.view.digest == saved.view.digest &&
          original.view.path == saved.view.path &&
          original.discovery == saved.discovery &&
          original.draft == saved.draft &&
          original.uri == saved.uri else {
          return Refused(
            "Promotion reservation no longer matches the approved Draft.",
          )
        }
        saved
      }
      Some(_) =>
        return Refused(
          "This item already has a different promotion. Use work show.",
        )
      None =>
        match draft_plan(ws, record, input) {
          Ok(p) => p
          Err(reason) => return Refused(reason)
        }
    }
    let view = plan.view
    if approval is Some(digest) && digest != view.digest {
      return Refused("Stale plan. Preview the promotion again.")
    }
    if view.complete {
      return Items([self.work_detail(record, ws)])
    }
    let (_, loaded, _) = self.load_products_under_lock(
      ws.ws_ref.workspace,
      ws.root,
    )
    if !loaded.writable_bundles.contains(input.bundle) {
      return Refused("Choose a writable local product bundle.")
    }
    let (rel, _, root_real) = match
      verify_sync_workspace_target(ws.root, view.path) {
      Ok(t) => t
      Err(reason) => return Refused(reason)
    }
    let existing = match read_contained_markdown(ws.root, view.path) {
      Ok(file) => file
      Err(reason) => return Refused(reason)
    }
    if existing is Some((_, text, _)) &&
      (record.promotion is None || text != plan.draft) {
      return Refused(
        "Draft conflict at " +
        view.path +
        ". File preserved. Check the discovery with ledger show " +
        view.discovery.to_string(),
      )
    }
    if record.promotion is None &&
      !(self.show_ledger_discovery({
        project: record.target.project,
        discovery_id: view.discovery,
      })
      is NotFound(..)) {
      return Refused("Discovery unavailable or already in use.")
    }
    if approval is None {
      return Items([
        {
          ..record.view(),
          promotion: Some({ ..view, preview: Some(plan.draft), }),
        },
      ])
    }
    if record.promotion is None {
      let reserved = self.reserve_promotion(record, plan)
      if reserved is Refused(_) {
        return reserved
      }
    }
    if self.ensure_discovery(plan.discovery) is Err(reason) {
      return Refused("Promotion reserved. Discovery pending. " + reason)
    }
    if existing is None {
      if write_new_product_file_exclusive(
          ws.root,
          rel,
          root_real,
          @utf8.encode(plan.draft),
        )
        is Err((_, reason)) {
        return Refused("Discovery recorded. Draft pending. " + reason)
      }
      self.invalidate_workspace_product_caches(ws.ws_ref.workspace, ws.root)
    }
    guard read_contained_markdown(ws.root, view.path) is Ok(Some((_, text, _))) &&
      text == plan.draft else {
      return Refused(
        "Discovery recorded. Check the changed Draft before retrying.",
      )
    }
    self.complete_promotion(record, view)
  })
  match result {
    Ok(reply) => reply
    Err(reason) => Refused(reason)
  }
}

///|
async fn App::reserve_promotion(
  self : App,
  record : Tracked,
  plan : Reservation[@app.WorkSource],
) -> @app.WorkReply noraise {
  self.update_work(record.target, record.id, fn(current) {
    guard current is Some(latest) &&
      latest.promotion is None &&
      latest.source == record.source else {
      return Err("Work changed. Preview the promotion again.")
    }
    Ok({ ..latest, promotion: Some(plan), })
  })
}

///|
async fn App::complete_promotion(
  self : App,
  record : Tracked,
  view : @app.PromotionView,
) -> @app.WorkReply noraise {
  self.update_work(record.target, record.id, fn(current) {
    guard current is Some(latest) &&
      latest.promotion is Some(saved) &&
      saved.view.digest == view.digest else {
      return Err("Draft written. Check the promotion reservation.")
    }
    Ok({
      ..latest,
      promotion: Some({ ..saved, view: { ..view, complete: true, }, }),
    })
  })
}

///|
/// Recompute this from the frozen approval, never from a refreshed title.
fn approval_digest(
  target : @app.WorkspaceRef,
  input : @app.PromoteItem,
  uri : String,
  discovery : @app.RecordLedgerDiscoveryRequest,
  draft : String,
  path : String,
) -> String {
  intake_hash(
    Json::array([
      target.to_json(),
      input.to_json(),
      Json::string(uri),
      discovery.to_json(),
      Json::string(draft),
      Json::string(path),
      Json::string("absent"),
    ]).stringify(),
  )
}
