// Isolated HTTP endpoint handlers for `/api/campaigns/*` (Delivery > Campaigns).
// Keeps `pkgs/server/site.mbt` and `pkgs/server/hub.mbt` seams minimal (<15 lines).

///|
async fn Site::campaign_workspace_roots(self : Site) -> Array[String] noraise {
  let ws_list = self.app.all_registered_workspaces()
  let roots : Array[String] = []
  for ws in ws_list {
    roots.push(ws.root.to_string())
  }
  roots
}

///|
fn Site::is_campaign_authorized(self : Site, request : Request) -> Bool {
  !self.stop.requested &&
  (
    self.has_user(request, header_key(request)) ||
    self.login.is_program(request)
  )
}

///|
fn parse_explain_diff_subroute(rest : String) -> (String, String)? {
  parse_item_action_subroute(rest, "explain-diff")
}

///|
fn parse_fix_run_subroute(rest : String) -> (String, String)? {
  parse_item_action_subroute(rest, "fix-run")
}

///|
fn parse_item_action_subroute(
  rest : String,
  action_name : String,
) -> (String, String)? {
  let parts : Array[String] = []
  for p in rest.split("/") {
    parts.push(p.to_owned())
  }
  if parts.length() == 4 &&
    parts[1] == "items" &&
    parts[3] == action_name &&
    @camp.is_safe_route_id(parts[0]) &&
    @camp.is_safe_route_id(parts[2]) {
    Some((parts[0], parts[2]))
  } else {
    None
  }
}

///|
fn explain_diff_error_reply(err : @campaigns.ExplainDiffError) -> Reply {
  match err {
    BadRequest(msg) => Reply::error(BadInput, msg)
    Forbidden(msg) => Reply::error(Forbidden, msg)
    NotFound(msg) => Reply::error(NotFound, msg)
    StaleItem(msg) => Reply::error(Refused, msg)
    AgentFailed(msg) => Reply::error(Unavailable, msg)
    Internal(msg) => Reply::error(InternalError, msg)
  }
}

///|
fn parse_briefing_subroute(rest : String) -> String? {
  guard rest.split_once("/") is Some((id_view, tail_view)) else { return None }
  let id = id_view.to_owned()
  let tail = tail_view.to_owned()
  if @camp.is_safe_route_id(id) && tail == "briefing" {
    Some(id)
  } else {
    None
  }
}

///|
/// Handles `GET /api/campaigns`, `GET /api/campaigns/:id`,
/// `GET /api/campaigns/:id/briefing`, and
/// `GET /api/campaigns/:id/items/:itemId/explain-diff`.
async fn Site::campaigns_get(self : Site, request : Request) -> Reply {
  guard @campaigns.is_hunt_campaigns_enabled() else {
    return Reply::error(NotFound, "Campaigns feature flag is disabled.")
  }
  guard self.is_campaign_authorized(request) else { return Reply(Forbidden) }
  let roots = self.campaign_workspace_roots()
  if request.path == "/api/campaigns" {
    let summaries = @campaigns.discover_campaigns(roots)
    let json = Json::array(summaries.iter().map(s => s.to_json()).collect())
    return Reply::json(Success, json)
  }
  guard request.path.strip_prefix("/api/campaigns/") is Some(rest_view) else {
    return Reply(NotFound)
  }
  let rest = rest_view.to_owned()
  if parse_explain_diff_subroute(rest) is Some((campaign_id, item_id)) {
    let root = match @campaigns.find_campaign_by_id(roots, campaign_id) {
      Some(r) => r
      None =>
        return Reply::error(
          NotFound,
          "Campaign '\{campaign_id}' was not found.",
        )
    }
    return match
      @campaigns.lookup_item_explain_diff(root, roots, campaign_id, item_id) {
      Ok(report) => Reply::json(Success, report.to_json())
      Err(err) => explain_diff_error_reply(err)
    }
  }
  if parse_briefing_subroute(rest) is Some(campaign_id) {
    let root = match @campaigns.find_campaign_by_id(roots, campaign_id) {
      Some(r) => r
      None =>
        return Reply::error(
          NotFound,
          "Campaign '\{campaign_id}' was not found.",
        )
    }
    let today = iso_date_from_unix_millis((self.app.now)())
    match @campaigns.load_campaign_detail(root, today~) {
      Err(msg) => return Reply::error(InternalError, msg)
      Ok(detail) => {
        let briefing = @camp.build_campaign_briefing(detail)
        let fmt = (request.query)("format").unwrap_or("json")
        return match fmt.trim().to_lower() {
          "slack-json" | "slack" => {
            let text = @camp.format_briefing_slack_json(briefing)
            let j = @json.parse(text) catch { _ => briefing.to_json() }
            Reply::json(Success, j)
          }
          "markdown" | "md" =>
            Reply(
              Success,
              kind="text/markdown; charset=utf-8",
              body=@utf8.encode(@camp.format_briefing_markdown(briefing)),
            )
          _ => Reply::json(Success, briefing.to_json())
        }
      }
    }
  }
  let campaign_id = rest
  if campaign_id.is_empty() || campaign_id.contains("/") {
    return Reply(NotFound)
  }
  match @campaigns.find_campaign_by_id(roots, campaign_id) {
    None => Reply::error(NotFound, "Campaign '\{campaign_id}' was not found.")
    Some(root) => {
      let today = iso_date_from_unix_millis((self.app.now)())
      match @campaigns.load_campaign_detail(root, today~) {
        Ok(detail) => {
          let enriched = self.resolve_campaign_context(detail)
          Reply::json(Success, enriched.to_json())
        }
        Err(msg) => Reply::error(InternalError, msg)
      }
    }
  }
}

///|
/// Handles `POST /api/campaigns/:id/stage-preview`, `POST /api/campaigns/:id/commit`,
/// `POST /api/campaigns/:id/pr-status`, and `POST /api/campaigns/:id/items/:itemId/explain-diff`.
async fn Site::campaigns_post(
  self : Site,
  request : Request,
  read : async () -> Result[Bytes, Reply],
) -> Reply {
  guard @campaigns.is_hunt_campaigns_enabled() else {
    return Reply::error(NotFound, "Campaigns feature flag is disabled.")
  }
  guard self.is_campaign_authorized(request) else { return Reply(Forbidden) }
  guard request.path.strip_prefix("/api/campaigns/") is Some(rest_view) else {
    return Reply(NotFound)
  }
  let rest = rest_view.to_owned()
  if parse_explain_diff_subroute(rest) is Some((campaign_id, item_id)) {
    let bytes = match read() {
      Ok(b) => b
      Err(reply) => return reply
    }
    let text = @utf8.decode(bytes) catch { _ => return Reply(BadInput) }
    let json = @json.parse(text, reject_duplicate_keys=true) catch {
      _ => return Reply(BadInput)
    }
    let req : @camp.ExplainDiffRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    let roots = self.campaign_workspace_roots()
    let root = match @campaigns.find_campaign_by_id(roots, campaign_id) {
      Some(r) => r
      None =>
        return Reply::error(
          NotFound,
          "Campaign '\{campaign_id}' was not found.",
        )
    }
    return match
      @campaigns.generate_item_explain_diff(
        root, roots, campaign_id, item_id, req,
      ) {
      Ok(report) => Reply::json(Success, report.to_json())
      Err(err) => explain_diff_error_reply(err)
    }
  }
  if parse_fix_run_subroute(rest) is Some((campaign_id, item_id)) {
    let bytes = match read() {
      Ok(b) => b
      Err(reply) => return reply
    }
    let text = @utf8.decode(bytes) catch { _ => return Reply(BadInput) }
    let json = @json.parse(text, reject_duplicate_keys=true) catch {
      _ => return Reply(BadInput)
    }
    let req : @camp.FixRunLaunchRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    let roots = self.campaign_workspace_roots()
    let root = match @campaigns.find_campaign_by_id(roots, campaign_id) {
      Some(r) => r
      None =>
        return Reply::error(
          NotFound,
          "Campaign '\{campaign_id}' was not found.",
        )
    }
    return self.launch_campaign_item_fix_run(root, item_id, req)
  }
  guard rest.split_once("/") is Some((id_view, action_view)) else {
    return Reply(NotFound)
  }
  let campaign_id = id_view.to_owned()
  let action = action_view.to_owned()
  if campaign_id.is_empty() ||
    (
      action != "stage-preview" &&
      action != "commit" &&
      action != "pr-status" &&
      action != "cursor"
    ) {
    return Reply(NotFound)
  }
  let bytes = match read() {
    Ok(b) => b
    Err(reply) => return reply
  }
  let text = @utf8.decode(bytes) catch { _ => return Reply(BadInput) }
  let json = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Reply(BadInput)
  }
  let roots = self.campaign_workspace_roots()
  let root = match @campaigns.find_campaign_by_id(roots, campaign_id) {
    Some(r) => r
    None =>
      return Reply::error(NotFound, "Campaign '\{campaign_id}' was not found.")
  }
  if action == "stage-preview" {
    let req : @camp.StagePreviewRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    match @campaigns.preview_campaign_session(root, req) {
      Ok(resp) => Reply::json(Success, resp.to_json())
      Err(msg) => Reply::error(BadInput, msg)
    }
  } else if action == "pr-status" {
    let req : @camp.PrStatusRefreshRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    let now_ms = (self.app.now)()
    let today = iso_date_from_unix_millis(now_ms)
    let observed_at = iso_timestamp_from_unix_millis(now_ms)
    match @campaigns.load_campaign_detail(root, today~) {
      Ok(detail) => {
        let resp = @campaigns.refresh_campaign_pr_statuses(
          root, detail, req, observed_at,
        )
        Reply::json(Success, resp.to_json())
      }
      Err(msg) => Reply::error(InternalError, msg)
    }
  } else if action == "cursor" {
    let req : @camp.CursorUpdateRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    let today = iso_date_from_unix_millis((self.app.now)())
    match @campaigns.load_campaign_detail(root, today~) {
      Ok(detail) => {
        let resp = @campaigns.save_campaign_cursor(root, req, detail)
        Reply::json(Success, resp.to_json())
      }
      Err(msg) => Reply::error(InternalError, msg)
    }
  } else {
    let req : @camp.CommitSessionRequest = @json.from_json(json) catch {
      _ => return Reply(BadInput)
    }
    let result = @campaigns.commit_campaign_session(root, req)
    Reply::json(Success, result.to_json())
  }
}
