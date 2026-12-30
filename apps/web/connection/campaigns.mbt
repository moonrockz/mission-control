// HTTP transport adapter for `/api/campaigns/*` (sole `extern "js"` boundary
// for campaign reads, YAML diff previews, and batched session commits).

///|
priv struct CampaignsChannel {
  origin : String
  key : ViewKey
  signal : @js_async.AbortSignal
}

///|
extern "js" fn campaigns_fetch_js(
  url : String,
  http_method : String,
  bearer : String,
  body : String,
  timeout_ms : Int32,
  signal : @js_async.AbortSignal,
) -> @js_async.Promise[String] =
  #| async (url, httpMethod, bearer, body, timeoutMs, signal) => {
  #|   if (signal.aborted) return "";
  #|   const controller = new AbortController();
  #|   const abort = () => controller.abort();
  #|   const timer = setTimeout(abort, timeoutMs > 0 ? timeoutMs : 30000);
  #|   signal.addEventListener("abort", abort, { once: true });
  #|   try {
  #|     const headers = { Authorization: bearer };
  #|     const init = {
  #|       method: httpMethod,
  #|       headers,
  #|       credentials: "same-origin",
  #|       redirect: "error",
  #|       cache: "no-store",
  #|       signal: controller.signal,
  #|     };
  #|     if (httpMethod === "POST") {
  #|       headers["Content-Type"] = "application/json";
  #|       init.body = body;
  #|     }
  #|     const response = await fetch(url, init);
  #|     const text = await response.text();
  #|     return response.status >= 200 && response.status < 300 ? text : "__ERR__:" + response.status + ":" + text;
  #|   } catch (err) {
  #|     return "__ERR__:0:" + String(err || "network error");
  #|   } finally {
  #|     clearTimeout(timer);
  #|     signal.removeEventListener("abort", abort);
  #|   }
  #| }

///|
async fn CampaignsChannel::request(
  self : CampaignsChannel,
  http_method : String,
  path : String,
  body : String,
  timeout_ms~ : Int32 = 30_000,
) -> Result[String, String] {
  let raw = campaigns_fetch_js(
    self.origin + path,
    http_method,
    "Bearer " + self.key.token.expose(),
    body,
    timeout_ms,
    self.signal,
  ).wait()
  if raw.is_empty() {
    return Err("Campaign request returned an empty response.")
  }
  match raw.strip_prefix("__ERR__:") {
    Some(rest) => Err("Campaign server error (" + rest.to_owned() + ")")
    None => Ok(raw)
  }
}

///|
/// Dispatches one `@state.CampaignsRequest` over the authenticated same-origin
/// HTTP channel and forwards the decoded `@state.CampaignsMsg` back to TEA.
pub fn start_campaigns_request(
  req : @state.CampaignsRequest,
  connection : Connection,
  send : (@state.Msg) -> Unit,
) -> Unit {
  guard connection.campaigns is Some(channel) else {
    let err = "Campaign API is unavailable on this connection."
    match req {
      FetchCampaigns => send(@state.Campaigns(ListFailed(err)))
      FetchCampaignDetail(_) => send(@state.Campaigns(DetailFailed(err)))
      PreviewCampaignSession(_, _) => send(@state.Campaigns(PreviewFailed(err)))
      CommitCampaignSession(_, _) => send(@state.Campaigns(CommitFailed(err)))
      LookupExplainDiff(_, item_id) =>
        send(@state.Campaigns(ExplainDiffLookupFailed(item_id, err)))
      GenerateExplainDiff(_, item_id, _) =>
        send(@state.Campaigns(ExplainDiffFailed(item_id, err)))
      RefreshPrStatuses(_, _) => send(@state.Campaigns(PrStatusesFailed(err)))
      UpdateCursor(_, _) => send(@state.Campaigns(CursorUpdateFailed(err)))
      LaunchFixRun(_, item_id, _) =>
        send(@state.Campaigns(FixRunLaunchFailed(item_id, err)))
    }
    return
  }
  ignore(
    @js_async.Promise::from_async(() => {
      match req {
        FetchCampaigns =>
          match channel.request("GET", "/api/campaigns", "") {
            Ok(text) => {
              let parsed : Result[Array[@camp.CampaignSummary], Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(list) => send(@state.Campaigns(ListLoaded(list)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      ListFailed("Could not decode campaign summaries."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(ListFailed(msg)))
          }
        FetchCampaignDetail(id) =>
          match channel.request("GET", "/api/campaigns/" + id, "") {
            Ok(text) => {
              let parsed : Result[@camp.CampaignDetail, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(detail) => send(@state.Campaigns(DetailLoaded(detail)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      DetailFailed("Could not decode campaign detail."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(DetailFailed(msg)))
          }
        PreviewCampaignSession(id, body) =>
          match
            channel.request(
              "POST",
              "/api/campaigns/" + id + "/stage-preview",
              body.to_json().stringify(),
            ) {
            Ok(text) => {
              let parsed : Result[@camp.StagePreviewResponse, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(resp) => send(@state.Campaigns(PreviewLoaded(resp)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      PreviewFailed("Could not decode diff preview."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(PreviewFailed(msg)))
          }
        CommitCampaignSession(id, body) =>
          match
            channel.request(
              "POST",
              "/api/campaigns/" + id + "/commit",
              body.to_json().stringify(),
            ) {
            Ok(text) => {
              let parsed : Result[@camp.CommitSessionResult, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(res) => send(@state.Campaigns(CommitReplied(res)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      CommitFailed("Could not decode commit result."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(CommitFailed(msg)))
          }
        LookupExplainDiff(campaign_id, item_id) =>
          match
            channel.request(
              "GET",
              "/api/campaigns/" +
              campaign_id +
              "/items/" +
              item_id +
              "/explain-diff",
              "",
            ) {
            Ok(text) => {
              let parsed : Result[@camp.ExplainDiffReport, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(report) =>
                  send(
                    @state.Campaigns(ExplainDiffLookupLoaded(item_id, report)),
                  )
                Err(_) =>
                  send(
                    @state.Campaigns(
                      ExplainDiffLookupFailed(
                        item_id, "Could not decode visual diff lookup.",
                      ),
                    ),
                  )
              }
            }
            Err(msg) =>
              send(@state.Campaigns(ExplainDiffLookupFailed(item_id, msg)))
          }
        GenerateExplainDiff(campaign_id, item_id, body) => {
          let timeout_ms : Int32 = if body.mode == "agent" ||
            body.mode == "auto" {
            180_000
          } else {
            30_000
          }
          match
            channel.request(
              "POST",
              "/api/campaigns/" +
              campaign_id +
              "/items/" +
              item_id +
              "/explain-diff",
              body.to_json().stringify(),
              timeout_ms~,
            ) {
            Ok(text) => {
              let parsed : Result[@camp.ExplainDiffReport, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(report) =>
                  send(@state.Campaigns(ExplainDiffLoaded(item_id, report)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      ExplainDiffFailed(
                        item_id, "Could not decode visual diff report.",
                      ),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(ExplainDiffFailed(item_id, msg)))
          }
        }
        RefreshPrStatuses(campaign_id, body) =>
          match
            channel.request(
              "POST",
              "/api/campaigns/" + campaign_id + "/pr-status",
              body.to_json().stringify(),
              timeout_ms=60_000,
            ) {
            Ok(text) => {
              let parsed : Result[@camp.PrStatusRefreshResponse, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(resp) => send(@state.Campaigns(PrStatusesLoaded(resp)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      PrStatusesFailed("Could not decode PR status response."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(PrStatusesFailed(msg)))
          }
        UpdateCursor(campaign_id, body) =>
          match
            channel.request(
              "POST",
              "/api/campaigns/" + campaign_id + "/cursor",
              body.to_json().stringify(),
            ) {
            Ok(text) => {
              let parsed : Result[@camp.CursorUpdateResponse, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(resp) => send(@state.Campaigns(CursorUpdated(resp)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      CursorUpdateFailed("Could not decode cursor response."),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(CursorUpdateFailed(msg)))
          }
        LaunchFixRun(campaign_id, item_id, body) =>
          match
            channel.request(
              "POST",
              "/api/campaigns/" + campaign_id + "/items/" + item_id + "/fix-run",
              body.to_json().stringify(),
            ) {
            Ok(text) => {
              let parsed : Result[@camp.FixRunLaunchResult, Error] = Ok(
                @json.from_json(@json.parse(text)),
              ) catch {
                e => Err(e)
              }
              match parsed {
                Ok(res) =>
                  send(@state.Campaigns(FixRunLaunchReplied(item_id, res)))
                Err(_) =>
                  send(
                    @state.Campaigns(
                      FixRunLaunchFailed(
                        item_id, "Could not decode fix-run launch response.",
                      ),
                    ),
                  )
              }
            }
            Err(msg) => send(@state.Campaigns(FixRunLaunchFailed(item_id, msg)))
          }
      }
    }),
  )
}
