///|
/// A review is private to this connection. Do not put the nonce, handle or
/// token into the app's observable call queue, event data or navigation.
priv struct GitHubChannel {
  url : String
  key : ViewKey
  signal : @js_async.AbortSignal
  take_token : () -> String
  mut active : GitHubReview?
}

///|
priv struct GitHubReview {
  nonce : String
  mut handle : @app.GitHubReviewHandle?
  mut clear_timer : () -> Unit
}

///|
extern "js" fn expire_prompt(ms : Int32, expire : () -> Unit) -> () -> Unit =
  #| (ms, expire) => {
  #|   const id = setTimeout(expire, ms);
  #|   return () => clearTimeout(id);
  #| }

///|
extern "js" fn client_nonce() -> String =
  #| () => Array.from(crypto.getRandomValues(new Uint8Array(32)), n => n.toString(16).padStart(2, '0')).join('')

///|
extern "js" fn github_post(
  url : String,
  bearer : String,
  nonce : String,
  handle : String,
  body : String,
  signal : @js_async.AbortSignal,
) -> @js_async.Promise[String] =
  #| async (url, bearer, nonce, handle, body, signal) => {
  #|   if (signal.aborted) return "";
  #|   const controller = new AbortController();
  #|   const abort = () => controller.abort();
  #|   const timer = setTimeout(abort, 30000);
  #|   signal.addEventListener("abort", abort, {once: true});
  #|   try {
  #|     const headers = { Authorization: bearer, "Content-Type": "application/json",
  #|       "X-Mission-Control-Client": nonce };
  #|     if (handle) headers["X-Mission-Control-Review"] = handle;
  #|     const response = await fetch(url, { method: "POST", headers, body,
  #|       credentials: "same-origin", redirect: "error", cache: "no-store", signal: controller.signal });
  #|     return response.status === 200 ? await response.text() : "";
  #|   } catch { return ""; }
  #|   finally { clearTimeout(timer); signal.removeEventListener("abort", abort); }
  #| }

///|
async fn GitHubChannel::post(
  self : GitHubChannel,
  session : GitHubReview,
  body : Json,
) -> String {
  github_post(
    self.url,
    "Bearer " + self.key.token.expose(),
    session.nonce,
    session.handle.map(h => h.header()).unwrap_or(""),
    body.stringify(),
    self.signal,
  ).wait()
}

///|
fn GitHubChannel::current(self : GitHubChannel, session : GitHubReview) -> Bool {
  self.active is Some(live) && physical_equal(live, session)
}

///|
fn GitHubChannel::retire(self : GitHubChannel) -> Unit {
  guard self.active is Some(old) else { return }
  self.active = None
  (old.clear_timer)()
  if old.handle is Some(_) {
    ignore(
      @js_async.Promise::from_async(() => {
        ignore(self.post(old, { "operation": "cancel" }) catch { _ => "" })
      }),
    )
  }
}

///|
async fn GitHubChannel::exchange(
  self : GitHubChannel,
  session : GitHubReview,
  intent : @app.GitHubIntent,
  body : Json,
) -> @app.GitHubAnswer {
  if session.handle is None {
    let start = @json.parse(
      self.post(session, { "operation": "start" }),
      reject_duplicate_keys=true,
    )
    session.handle = Some(@app.GitHubReviewHandle::parse(start))
    if !self.current(session) {
      ignore(self.post(session, { "operation": "cancel" }))
      return Cancelled
    }
  }
  if intent is Poll {
    @async.sleep(2000)
  }
  guard self.current(session) else { return Cancelled }
  let response = @json.parse(
    self.post(session, body),
    reject_duplicate_keys=true,
  )
  if intent is Reselect {
    guard session.handle is Some(previous) else { fail("Missing review") }
    let (handle, answer) = previous.reselect(response)
    session.handle = Some(handle)
    if !self.current(session) {
      ignore(self.post(session, { "operation": "cancel" }))
      return Cancelled
    }
    return answer
  }
  @app.GitHubAnswer::parse(response)
}

///|
fn Connection::start_github(
  self : Connection,
  epoch : Int32,
  intent : @app.GitHubIntent,
  send : (@state.Msg) -> Unit,
) -> Unit {
  let reply = result => send(@state.SetupChanged(GitHubReply(epoch, result)))
  guard self.github is Some(channel) else {
    reply(None)
    return
  }
  let session = match intent {
    Cancel => {
      channel.retire()
      return
    }
    Select(_, ..)
    | SelectAccount(..)
    | Reselect
    | Confirm(..)
    | Poll
    | Cleanup
    | CheckReads => {
      guard channel.active is Some(old) else {
        reply(None)
        return
      }
      old
    }
    _ => {
      channel.retire()
      let new_review = GitHubReview::{
        nonce: client_nonce(),
        handle: None,
        clear_timer: () => (),
      }
      channel.active = Some(new_review)
      new_review
    }
  }
  let body = intent.body()
  if intent is (Token | PrepareReads({ credential: Pat, .. })) &&
    body is Object(fields) {
    let value = (channel.take_token)()
    guard !value.is_empty() else {
      channel.retire()
      reply(None)
      return
    }
    fields["token"] = Json::string(value)
  }
  ignore(
    @js_async.Promise::from_async(() => {
      let result = Some(channel.exchange(session, intent, body)) catch {
        _ => None
      }
      if channel.current(session) {
        (session.clear_timer)()
        if result is Some(Pending(_, ms)) {
          session.clear_timer = expire_prompt(ms, () => {
            if channel.current(session) {
              channel.retire()
              send(@state.SetupChanged(GitHubReply(epoch + 1, None)))
            }
          })
        }
        if result is Some(Finished(_) | ReadResult(_)) {
          // Confirmation consumes the handle. Do not send it a second time.
          channel.active = None
        } else if result is None {
          channel.retire()
        }
        reply(result)
      }
    }),
  )
}
