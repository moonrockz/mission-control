// Read-only server-side federation resolver tying a `hunt-bundle.v1` campaign
// into Mission Control's existing Planning, Knowledge, OpenSpec Intent,
// Products, Process/Automations, and Live Runs primitives.
//
// Mirrors `PlanningLink { path, target? }`: every reference resolves cleanly or
// degrades per subsystem (`unresolved` / `unavailable` / `blocked`) without
// ever failing `GET /api/campaigns/:id`.

///|
fn norm_path_prefix(root : String) -> String {
  let trimmed = root.trim_end(chars="/").to_owned()
  trimmed + "/"
}

///|
fn workspace_matches_campaign(ws_root : String, campaign_root : String) -> Bool {
  let ws_clean = ws_root.trim_end(chars="/").to_owned()
  let camp_clean = campaign_root.trim_end(chars="/").to_owned()
  camp_clean == ws_clean || camp_clean.has_prefix(norm_path_prefix(ws_clean))
}

///|
fn link_matches_doc(
  target_ref : String,
  bundle_label : String,
  doc_path : String,
  doc_name : String,
  doc_title : String,
  doc_bundle : String,
  doc_rel_path : String,
) -> Bool {
  let ref_clean = target_ref.trim().to_owned()
  let ref_lower = ref_clean.to_lower()
  if !doc_name.is_empty() && doc_name.to_lower() == ref_lower {
    return true
  }
  if !doc_title.is_empty() && doc_title.to_lower() == ref_lower {
    return true
  }
  let full_okf = doc_bundle + ":" + doc_rel_path
  if full_okf.to_lower() == ref_lower {
    return true
  }
  if !bundle_label.is_empty() && !doc_path.is_empty() {
    let b_match = doc_bundle.to_lower() == bundle_label.to_lower()
    let p_norm = if doc_path.has_prefix("/") {
      doc_path
    } else {
      "/" + doc_path
    }
    let d_norm = if doc_rel_path.has_prefix("/") {
      doc_rel_path
    } else {
      "/" + doc_rel_path
    }
    if b_match && d_norm.to_lower() == p_norm.to_lower() {
      return true
    }
  }
  let p_ref = if ref_clean.has_prefix("/") {
    ref_clean
  } else {
    "/" + ref_clean
  }
  let d_norm = if doc_rel_path.has_prefix("/") {
    doc_rel_path
  } else {
    "/" + doc_rel_path
  }
  d_norm.to_lower() == p_ref.to_lower()
}

///|
fn ws_order_for_link(
  link : @camp.ResolvedCampaignLink,
  owning : ResolvedWorkspace?,
  all_ws : Array[ResolvedWorkspace],
) -> Array[(ResolvedWorkspace, Bool)] {
  let out : Array[(ResolvedWorkspace, Bool)] = []
  let seen : Map[String, Bool] = Map([])
  let add = fn(ws : ResolvedWorkspace, is_cross : Bool) {
    let key = ws.ws_ref.project.to_string() +
      "/" +
      ws.ws_ref.workspace.to_string()
    if !seen.contains(key) {
      seen[key] = true
      out.push((ws, is_cross))
    }
  }
  // If link specifies explicit workspace override, prioritize matching workspace(s).
  if !link.workspace_name.is_empty() || !link.workspace_project.is_empty() {
    for ws in all_ws {
      let proj_ok = link.workspace_project.is_empty() ||
        ws.ws_ref.project.to_string() == link.workspace_project ||
        ws.project_title.to_lower() == link.workspace_project.to_lower()
      let ws_ok = link.workspace_name.is_empty() ||
        ws.name.to_lower() == link.workspace_name.to_lower() ||
        ws.ws_ref.workspace.to_string() == link.workspace_name
      if proj_ok && ws_ok {
        let is_cross = match owning {
          Some(ow) => ow.ws_ref != ws.ws_ref
          None => true
        }
        add(ws, is_cross)
      }
    }
  }
  if owning is Some(ow) {
    add(ow, false)
  }
  for ws in all_ws {
    let is_cross = match owning {
      Some(ow) => ow.ws_ref != ws.ws_ref
      None => true
    }
    add(ws, is_cross)
  }
  out
}

///|
/// Enriches a loaded `CampaignDetail` with server-resolved native Mission
/// Control links (`Planning`, `Knowledge`, `Intent/OpenSpec`, `Products`,
/// `Process/Automations`), reverse-discovered `WireEffortKind::Campaign`
/// ledger links, and matching `LiveRunLevel::Campaign` runs/triggers.
async fn Site::resolve_campaign_context(
  self : Site,
  detail : @camp.CampaignDetail,
) -> @camp.CampaignDetail noraise {
  let all_ws = self.app.all_registered_workspaces()
  let mut owning : ResolvedWorkspace? = None
  for ws in all_ws {
    if workspace_matches_campaign(ws.root.to_string(), detail.summary.root_path) {
      owning = Some(ws)
      break
    }
  }
  let ov = detail.overview
  let problems : Array[String] = ov.problems.copy()
  let effort_id = if ov.effort_id.trim().is_empty() {
    detail.summary.id
  } else {
    ov.effort_id.trim().to_owned()
  }
  // Determine which subsystems are needed so we only query what's relevant.
  let need_planning = true // Always check owning workspace for reverse Campaign effort links
  let mut need_knowledge = false
  let mut need_intent = false
  let mut need_products = false
  let mut need_automations = false
  for link in ov.links {
    match link.kind {
      "knowledge" | "runbook" => need_knowledge = true
      "intent" | "spec" => need_intent = true
      "product" => need_products = true
      "automation" => need_automations = true
      _ => ()
    }
  }
  let planning_cache : Map[String, Result[@app.PlanningReport, String]] = Map([])
  let knowledge_cache : Map[String, Result[@app.WorkspaceKnowledge, String]] = Map([],
  )
  let intent_cache : Map[String, Result[@app.WorkspaceIntent, String]] = Map([])
  let products_cache : Map[String, Result[@app.ProductsReport, String]] = Map([])
  let triggers_cache : Map[String, Result[@app.TriggerReport, String]] = Map([])
  let ws_key = fn(ws : ResolvedWorkspace) -> String {
    ws.ws_ref.project.to_string() + "/" + ws.ws_ref.workspace.to_string()
  }
  let get_planning = async fn(
    ws : ResolvedWorkspace,
  ) -> Result[@app.PlanningReport, String] noraise {
    let key = ws_key(ws)
    if planning_cache.get(key) is Some(cached) {
      return cached
    }
    let res : Result[@app.PlanningReport, String] = match
      self.app.list_planning({
        workspace: ws.ws_ref,
        scope: Private,
        attached: false,
      }) {
      Available(report) => Ok(report)
      Unavailable(reason) => Err(reason)
    }
    planning_cache[key] = res
    res
  }
  let get_knowledge = async fn(
    ws : ResolvedWorkspace,
  ) -> Result[@app.WorkspaceKnowledge, String] noraise {
    let key = ws_key(ws)
    if knowledge_cache.get(key) is Some(cached) {
      return cached
    }
    let res : Result[@app.WorkspaceKnowledge, String] = Ok(
      self.app.list_workspace_knowledge(ws.ws_ref),
    ) catch {
      Refusal(reason) => Err(reason)
    }
    knowledge_cache[key] = res
    res
  }
  let get_intent = async fn(
    ws : ResolvedWorkspace,
  ) -> Result[@app.WorkspaceIntent, String] noraise {
    let key = ws_key(ws)
    if intent_cache.get(key) is Some(cached) {
      return cached
    }
    let res : Result[@app.WorkspaceIntent, String] = Ok(
      self.app.list_workspace_intent(ws.ws_ref),
    ) catch {
      Refusal(reason) => Err(reason)
    }
    intent_cache[key] = res
    res
  }
  let get_products = async fn(
    ws : ResolvedWorkspace,
  ) -> Result[@app.ProductsReport, String] noraise {
    let key = ws_key(ws)
    if products_cache.get(key) is Some(cached) {
      return cached
    }
    let res : Result[@app.ProductsReport, String] = try {
      match self.app.list_products(ws.ws_ref) {
        Available(rep) => Ok(rep)
        Unavailable(reason) => Err(reason)
      }
    } catch {
      Refusal(reason) => Err(reason)
    }
    products_cache[key] = res
    res
  }
  let get_triggers = async fn(
    ws : ResolvedWorkspace,
  ) -> Result[@app.TriggerReport, String] noraise {
    let key = ws.ws_ref.project.to_string()
    if triggers_cache.get(key) is Some(cached) {
      return cached
    }
    let res : Result[@app.TriggerReport, String] = Ok(
      self.app.read_triggers({
        project: ws.ws_ref.project,
        run: None,
        query: List,
      }),
    ) catch {
      Refusal(reason) => Err(reason)
    }
    triggers_cache[key] = res
    res
  }
  let resolved_links : Array[@camp.ResolvedCampaignLink] = []
  let seen_link_keys : Map[String, Bool] = Map([])
  let record_link = fn(link : @camp.ResolvedCampaignLink) {
    let k = link.kind +
      "|" +
      link.target_ref.to_lower() +
      "|" +
      link.target_id.to_lower()
    if !seen_link_keys.contains(k) {
      seen_link_keys[k] = true
      resolved_links.push(link)
    }
  }
  if all_ws.is_empty() && !ov.links.is_empty() {
    let has_internal = ov.links.iter().any(l => l.kind != "external")
    if has_internal {
      problems.push(
        "Campaign is loaded outside registered workspaces; internal Mission Control links cannot be resolved.",
      )
    }
  }
  // 1. Resolve every declared link.
  for link in ov.links {
    if link.kind == "external" {
      record_link(link)
      continue
    }
    let candidates = ws_order_for_link(link, owning, all_ws)
    let mut matched : @camp.ResolvedCampaignLink? = None
    let mut last_unavail = ""
    match link.kind {
      "roadmap" | "milestone" | "workstream" if need_planning =>
        for pair in candidates {
          let (ws, is_cross) = pair
          match get_planning(ws) {
            Err(reason) => last_unavail = reason
            Ok(report) => {
              let status_ok = if is_cross {
                "cross_workspace"
              } else {
                "resolved"
              }
              if link.kind == "roadmap" {
                for rm in report.roadmaps {
                  let doc = rm.document
                  if link_matches_doc(
                      link.target_ref,
                      link.bundle_label,
                      link.document_path,
                      doc.name,
                      doc.title,
                      doc.bundle_label,
                      doc.document_path,
                    ) {
                    matched = Some({
                      ..link,
                      label: if link.label.is_empty() {
                        doc.title
                      } else {
                        link.label
                      },
                      status: status_ok,
                      workspace_project: ws.ws_ref.project.to_string(),
                      workspace_name: ws.ws_ref.workspace.to_string(),
                      bundle_label: doc.bundle_label,
                      document_path: doc.document_path,
                      target_id: doc.name,
                    })
                    break
                  }
                }
              } else if link.kind == "milestone" {
                for ms in report.milestones {
                  let doc = ms.document
                  let id_match = match ms.id {
                    Some(mid) =>
                      mid.to_lower() ==
                      link.target_ref.trim().to_owned().to_lower()
                    None => false
                  }
                  if id_match ||
                    link_matches_doc(
                      link.target_ref,
                      link.bundle_label,
                      link.document_path,
                      doc.name,
                      doc.title,
                      doc.bundle_label,
                      doc.document_path,
                    ) {
                    matched = Some({
                      ..link,
                      label: if link.label.is_empty() {
                        doc.title
                      } else {
                        link.label
                      },
                      status: status_ok,
                      workspace_project: ws.ws_ref.project.to_string(),
                      workspace_name: ws.ws_ref.workspace.to_string(),
                      bundle_label: doc.bundle_label,
                      document_path: doc.document_path,
                      target_id: doc.name,
                    })
                    break
                  }
                }
              } else {
                for wstream in report.workstreams {
                  let id_match = match wstream.id {
                    Some(wid) =>
                      wid.to_lower() ==
                      link.target_ref.trim().to_owned().to_lower()
                    None => false
                  }
                  let title_match = wstream.title.to_lower() ==
                    link.target_ref.trim().to_owned().to_lower()
                  let doc_match = match wstream.document {
                    Some(doc) =>
                      link_matches_doc(
                        link.target_ref,
                        link.bundle_label,
                        link.document_path,
                        doc.name,
                        doc.title,
                        doc.bundle_label,
                        doc.document_path,
                      )
                    None => false
                  }
                  if id_match || title_match || doc_match {
                    let (b_lbl, d_path, t_id) = match wstream.document {
                      Some(doc) =>
                        (doc.bundle_label, doc.document_path, doc.name)
                      None => ("", "", wstream.id.unwrap_or(wstream.title))
                    }
                    matched = Some({
                      ..link,
                      label: if link.label.is_empty() {
                        wstream.title
                      } else {
                        link.label
                      },
                      status: status_ok,
                      workspace_project: ws.ws_ref.project.to_string(),
                      workspace_name: ws.ws_ref.workspace.to_string(),
                      bundle_label: b_lbl,
                      document_path: d_path,
                      target_id: t_id,
                    })
                    break
                  }
                }
              }
              if matched is Some(_) {
                break
              }
            }
          }
        }
      "knowledge" | "runbook" if need_knowledge =>
        for pair in candidates {
          let (ws, is_cross) = pair
          match get_knowledge(ws) {
            Err(reason) => last_unavail = reason
            Ok(kb) => {
              let status_ok = if is_cross {
                "cross_workspace"
              } else {
                "resolved"
              }
              for doc in kb.documents {
                let bundle_name = doc.bundle_name.to_string()
                let doc_name = bundle_name + ":" + doc.bundle_path
                if link_matches_doc(
                    link.target_ref,
                    link.bundle_label,
                    link.document_path,
                    doc_name,
                    doc.title,
                    bundle_name,
                    doc.bundle_path,
                  ) ||
                  doc.id == link.target_ref.trim().to_owned() {
                  matched = Some({
                    ..link,
                    label: if link.label.is_empty() {
                      doc.title
                    } else {
                      link.label
                    },
                    status: status_ok,
                    workspace_project: ws.ws_ref.project.to_string(),
                    workspace_name: ws.ws_ref.workspace.to_string(),
                    bundle_label: bundle_name,
                    document_path: doc.bundle_path,
                    target_id: doc.id,
                  })
                  break
                }
              }
              if matched is Some(_) {
                break
              }
            }
          }
        }
      "intent" | "spec" if need_intent =>
        for pair in candidates {
          let (ws, is_cross) = pair
          match get_intent(ws) {
            Err(reason) => last_unavail = reason
            Ok(intent) => {
              let status_ok = if is_cross {
                "cross_workspace"
              } else {
                "resolved"
              }
              let ref_low = link.target_ref.trim().to_owned().to_lower()
              if link.kind == "intent" {
                for it in intent.items {
                  if it.id.to_lower() == ref_low ||
                    it.slug.to_lower() == ref_low ||
                    it.title.to_lower() == ref_low ||
                    it.origin_path.to_lower() == ref_low {
                    matched = Some({
                      ..link,
                      label: if link.label.is_empty() {
                        it.title
                      } else {
                        link.label
                      },
                      status: status_ok,
                      workspace_project: ws.ws_ref.project.to_string(),
                      workspace_name: ws.ws_ref.workspace.to_string(),
                      target_id: it.id,
                    })
                    break
                  }
                }
              } else {
                for sp in intent.specs {
                  let sp_path = sp.path.to_lower()
                  let sp_title = sp.title.to_lower()
                  if sp_path == ref_low ||
                    sp_path.contains(ref_low) ||
                    sp_title == ref_low {
                    matched = Some({
                      ..link,
                      label: if link.label.is_empty() {
                        sp.title
                      } else {
                        link.label
                      },
                      status: status_ok,
                      workspace_project: ws.ws_ref.project.to_string(),
                      workspace_name: ws.ws_ref.workspace.to_string(),
                      document_path: sp.path,
                      target_id: sp.path,
                    })
                    break
                  }
                }
              }
              if matched is Some(_) {
                break
              }
            }
          }
        }
      "product" if need_products =>
        for pair in candidates {
          let (ws, is_cross) = pair
          match get_products(ws) {
            Err(reason) => last_unavail = reason
            Ok(rep) => {
              let status_ok = if is_cross {
                "cross_workspace"
              } else {
                "resolved"
              }
              for prod in rep.products {
                let doc_name = prod.bundle_label + ":" + prod.document_path
                if link_matches_doc(
                    link.target_ref,
                    link.bundle_label,
                    link.document_path,
                    doc_name,
                    prod.title,
                    prod.bundle_label,
                    prod.document_path,
                  ) {
                  matched = Some({
                    ..link,
                    label: if link.label.is_empty() {
                      prod.title
                    } else {
                      link.label
                    },
                    status: status_ok,
                    workspace_project: ws.ws_ref.project.to_string(),
                    workspace_name: ws.ws_ref.workspace.to_string(),
                    bundle_label: prod.bundle_label,
                    document_path: prod.document_path,
                    target_id: doc_name,
                  })
                  break
                }
              }
              if matched is Some(_) {
                break
              }
            }
          }
        }
      "automation" if need_automations =>
        for pair in candidates {
          let (ws, is_cross) = pair
          match get_triggers(ws) {
            Err(reason) => last_unavail = reason
            Ok(rep) => {
              let status_ok = if is_cross {
                "cross_workspace"
              } else {
                "resolved"
              }
              let ref_low = link.target_ref.trim().to_owned().to_lower()
              for entry in rep.entries {
                let rule_id = entry.rule.text
                if rule_id.to_lower() == ref_low {
                  matched = Some({
                    ..link,
                    label: if link.label.is_empty() {
                      rule_id
                    } else {
                      link.label
                    },
                    status: status_ok,
                    workspace_project: ws.ws_ref.project.to_string(),
                    workspace_name: ws.ws_ref.workspace.to_string(),
                    target_id: rule_id,
                  })
                  break
                }
              }
              if matched is Some(_) {
                break
              }
            }
          }
        }
      _ => ()
    }
    match matched {
      Some(m) => record_link(m)
      None =>
        if !last_unavail.is_empty() {
          record_link({ ..link, status: "unavailable", reason: last_unavail, })
        } else {
          record_link({
            ..link,
            status: "unresolved",
            reason: "Not found in registered workspaces.",
          })
        }
    }
  }
  // 2. Reverse-discover ledger links (`WireEffortKind::Campaign` / `effort_id`)
  //    and live runs / matching triggers on the owning workspace.
  let live_matches : Array[@camp.CampaignLiveMatch] = []
  let eff_low = effort_id.to_lower()
  if owning is Some(ow) {
    if get_planning(ow) is Ok(report) {
      for ms in report.milestones {
        if ms.work is Counted(counts) {
          let counted_here = counts.efforts
            .iter()
            .any(e => e.id.to_string().to_lower() == eff_low)
          if counted_here {
            let doc = ms.document
            record_link({
              kind: "milestone",
              target_ref: doc.name,
              label: doc.title,
              status: "resolved",
              source: "ledger",
              workspace_project: ow.ws_ref.project.to_string(),
              workspace_name: ow.ws_ref.workspace.to_string(),
              bundle_label: doc.bundle_label,
              document_path: doc.document_path,
              target_id: doc.name,
              archived: false,
              reason: "",
            })
          }
        }
      }
      for wstream in report.workstreams {
        let is_camp_kind = wstream.kind is Some(Campaign)
        let id_match = match wstream.id {
          Some(wid) => wid.to_lower() == eff_low
          None => false
        }
        if is_camp_kind && id_match {
          live_matches.push({
            kind: "effort",
            id: wstream.id.unwrap_or(effort_id),
            title: wstream.title,
            status: "linked",
            workspace_project: ow.ws_ref.project.to_string(),
            workspace_name: ow.ws_ref.workspace.to_string(),
          })
        }
      }
    }
    // Check live runs for Campaign-level or effort-matching runs
    let runs_res : Result[@app.ProjectRuns, String] = Ok(
      self.app.list_runs(ow.ws_ref.project),
    ) catch {
      Refusal(reason) => Err(reason)
    }
    if runs_res is Ok(Available(runs_report)) {
      for run in runs_report.runs {
        let run_name = run.name.to_string()
        let is_camp_run = run.kind is Campaign
        let matches_id = run_name.to_lower().contains(eff_low) ||
          run.branch
          .map(b => b.to_string().to_lower().contains(eff_low))
          .unwrap_or(false)
        if is_camp_run || matches_id {
          live_matches.push({
            kind: "run",
            id: run_name,
            title: run_name,
            status: if is_camp_run {
              "campaign"
            } else {
              "active"
            },
            workspace_project: ow.ws_ref.project.to_string(),
            workspace_name: ow.ws_ref.workspace.to_string(),
          })
        }
      }
    }
    // Check triggers matching declared automation links or campaign effort_id
    if get_triggers(ow) is Ok(trig_rep) {
      let declared_auto_ids : Map[String, Bool] = Map([])
      for l in resolved_links {
        if l.kind == "automation" {
          declared_auto_ids[l.target_ref.to_lower()] = true
        }
      }
      for entry in trig_rep.entries {
        let rule_id = entry.rule.text
        let rlow = rule_id.to_lower()
        if declared_auto_ids.contains(rlow) || rlow.contains(eff_low) {
          let trig_status = match entry.detail {
            Definition(def) => if def.paused { "paused" } else { "active" }
            _ => "active"
          }
          live_matches.push({
            kind: "automation",
            id: rule_id,
            title: rule_id,
            status: trig_status,
            workspace_project: ow.ws_ref.project.to_string(),
            workspace_name: ow.ws_ref.workspace.to_string(),
          })
        }
      }
    }
  }
  let mut items_with_runs = detail.items
  if owning is Some(ow) {
    if self.app.live_runs.list_project_summaries(ow.ws_ref.project)
      is Known(live_summaries) {
      if !live_summaries.is_empty() {
        let joined : Array[@camp.CampaignItem] = []
        for item in detail.items {
          if item.redacted {
            joined.push(item)
            continue
          }
          let id_low = item.id.to_lower()
          let matched_runs : Array[@camp.ItemLiveRunLink] = []
          for lr in live_summaries {
            let run_id_s = lr.run_id.to_string()
            let wi_s = lr.binding
              .work_item()
              .map(w => w.to_string())
              .unwrap_or("")
            let br_s = lr.binding.branch().map(b => b.to_string()).unwrap_or("")
            let ch_s = lr.binding.change().map(c => c.to_string()).unwrap_or("")
            let hit = wi_s.to_lower() == id_low ||
              run_id_s.to_lower().contains(id_low) ||
              br_s.to_lower().contains(id_low) ||
              ch_s.to_lower().contains(id_low)
            if hit {
              matched_runs.push({
                run_id: run_id_s,
                workflow: lr.workflow.to_string(),
                stage: lr.stage.to_string(),
                status: lr.status.label(),
                branch: br_s,
                open_blocked_count: lr.open_blocked_count,
                updated_at: iso_timestamp_from_unix_millis(lr.updated_at),
              })
            }
          }
          if matched_runs.is_empty() {
            joined.push(item)
          } else {
            joined.push({ ..item, live_runs: matched_runs, })
          }
        }
        items_with_runs = joined
      }
    }
  }
  {
    ..detail,
    items: items_with_runs,
    overview: { ..ov, links: resolved_links, live_matches, problems, },
  }
}

///|
/// Launches a confirmed D18 fix workflow run via `LiveRunService` for a
/// non-redacted campaign item, broadcasting `live_run_changed` via SignalR.
/// Hard-blocks `redacted: true` items with `Forbidden`.
async fn Site::launch_campaign_item_fix_run(
  self : Site,
  campaign_root : String,
  item_id : String,
  req : @camp.FixRunLaunchRequest,
) -> Reply noraise {
  if !req.confirmed {
    return Reply::error(
      BadInput,
      "Fix run launch requires explicit confirmation (confirmed: true).",
    )
  }
  let today = iso_date_from_unix_millis((self.app.now)())
  let detail = match @campaigns.load_campaign_detail(campaign_root, today~) {
    Ok(d) => d
    Err(msg) => return Reply::error(InternalError, msg)
  }
  let mut found : @camp.CampaignItem? = None
  for it in detail.items {
    if it.id == item_id {
      found = Some(it)
      break
    }
  }
  guard found is Some(item) else {
    return Reply::error(NotFound, "Campaign item '\{item_id}' was not found.")
  }
  if item.redacted || !item.fix_launch_allowed {
    return Reply::error(
      Forbidden,
      "Fix-agent launch is hard-blocked on redacted item '\{item_id}'.",
    )
  }
  let all_ws = self.app.all_registered_workspaces()
  let mut owning : ResolvedWorkspace? = None
  for ws in all_ws {
    if workspace_matches_campaign(ws.root.to_string(), campaign_root) {
      owning = Some(ws)
      break
    }
  }
  guard owning is Some(ow) else {
    let res : @camp.FixRunLaunchResult = {
      ok: false,
      run_id: "",
      workflow: "",
      stage: "",
      status: "unavailable",
      error: "No registered Mission Control workspace owns this campaign root; register the project workspace to link LiveRunService.",
    }
    return Reply::json(Success, res.to_json())
  }
  let wf_files = read_project_workflow_files(ow.root)
  let ws_wf = @core.WorkspaceWorkflow::of_files(wf_files)
  let effective_wf = ws_wf.effective
  let chosen_wf_name = if req.workflow.trim().is_empty() {
    effective_wf.name.to_string()
  } else {
    req.workflow.trim().to_owned()
  }
  let chosen_stage = if !effective_wf.stages.is_empty() {
    effective_wf.stages[0].id.to_string()
  } else {
    ""
  }
  if chosen_wf_name.is_empty() || chosen_stage.is_empty() {
    let res : @camp.FixRunLaunchResult = {
      ok: false,
      run_id: "",
      workflow: chosen_wf_name,
      stage: "",
      status: "unavailable",
      error: "No workflow definition with stages is configured in this workspace (.mission-control/workflows/*.yaml).",
    }
    return Reply::json(Success, res.to_json())
  }
  let wi_ref = @app.WorkItemRef(item.id) catch {
    _ => {
      let res : @camp.FixRunLaunchResult = {
        ok: false,
        run_id: "",
        workflow: chosen_wf_name,
        stage: chosen_stage,
        status: "invalid",
        error: "Item ID '\{item.id}' is not a valid LiveRun WorkItemRef.",
      }
      return Reply::json(Success, res.to_json())
    }
  }
  let wf_name = @app.WireWorkflowName(chosen_wf_name) catch {
    _ =>
      return Reply::json(
        Success,
        (
          {
            ok: false,
            run_id: "",
            workflow: chosen_wf_name,
            stage: chosen_stage,
            status: "invalid",
            error: "Invalid workflow name.",
          } : @camp.FixRunLaunchResult).to_json(),
      )
  }
  let stage_id = @app.WireStageId(chosen_stage) catch {
    _ =>
      return Reply::json(
        Success,
        (
          {
            ok: false,
            run_id: "",
            workflow: chosen_wf_name,
            stage: chosen_stage,
            status: "invalid",
            error: "Invalid workflow stage ID.",
          } : @camp.FixRunLaunchResult).to_json(),
      )
  }
  let binding = @app.LiveRunBinding(level=Change, work_item=wi_ref) catch {
    err =>
      return Reply::json(
        Success,
        (
          {
            ok: false,
            run_id: "",
            workflow: chosen_wf_name,
            stage: chosen_stage,
            status: "invalid",
            error: err.message(),
          } : @camp.FixRunLaunchResult).to_json(),
      )
  }
  let start_req : @app.StartLiveRunRequest = {
    project: ow.ws_ref.project,
    run_id: None,
    binding,
    workflow: wf_name,
    stage: stage_id,
    step: None,
    policy: None,
  }
  let launched : Result[@app.LiveRunDetail, String] = Ok(
    self.app.live_runs.start_live_run(start_req, ow.root),
  ) catch {
    Refusal(reason) => Err(reason)
  }
  match launched {
    Ok(run_detail) => {
      let res : @camp.FixRunLaunchResult = {
        ok: true,
        run_id: run_detail.summary.run_id.to_string(),
        workflow: run_detail.summary.workflow.to_string(),
        stage: run_detail.summary.stage.to_string(),
        status: run_detail.summary.status.label(),
        error: "",
      }
      Reply::json(Success, res.to_json())
    }
    Err(reason) => {
      let res : @camp.FixRunLaunchResult = {
        ok: false,
        run_id: "",
        workflow: chosen_wf_name,
        stage: chosen_stage,
        status: "refused",
        error: reason,
      }
      Reply::json(Success, res.to_json())
    }
  }
}
