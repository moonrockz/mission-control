///|
/// The content type of a page.
let html : String = "text/html; charset=utf-8"

///|
/// The element of the icon. The picture is in the page, because a browser without a
/// session also gets pages.
let icon_link : String = "<link rel=\"icon\" type=\"image/png\" href=\"\{@ui.icon_url}\">"

///|
/// The rule of a policy that permits `icon_link`.
let icon_rule : String = "img-src data:"

///|
/// The title of each page. An instance name has only letters, digits and hyphens,
/// so it is safe in HTML and in an attribute.
fn title_of(instance : @app.InstanceName) -> String {
  match instance.to_string() {
    "stable" => "Mission Control"
    name => "Mission Control (\{name})"
  }
}

///|
/// The page of the UI. It has no data of the user. The name of the instance is there
/// for a view that cannot connect.
fn ui_page(
  instance : @app.InstanceName,
  port : @core.Port,
  surface : @app.Surface,
) -> Reply {
  let attribute = match surface {
    Browser => ""
    Desktop => " data-surface=\"desktop\""
  }
  let page =
    $|<!doctype html>
    $|<html lang="en" data-instance="\{instance.to_string()}"\{attribute}>
    $|<head>
    $|<meta charset="utf-8">
    $|<meta name="viewport" content="width=device-width, initial-scale=1">
    $|<meta name="mc-build" content="\{@contracts.build_description()}">
    $|<title>\{title_of(instance)}</title>
    $|\{icon_link}
    $|</head>
    $|<body>
    $|<div id="app"></div>
    $|<noscript>Mission Control needs JavaScript.</noscript>
    $|<script src="/app.js"></script>
    $|</body>
    $|</html>
    $|
  // The UI sets inline styles. Some browsers do not read 'self' as the WebSocket of
  // the same address, so the policy names it.
  let policy = [
    "default-src 'none'",
    "script-src 'self'",
    "frame-src http://127.0.0.1:\{port.to_int()}/review-frame",
    "style-src 'self' 'unsafe-inline'",
    "connect-src 'self' ws://127.0.0.1:\{port.to_int()}",
    icon_rule,
    closed_rules,
  ].join("; ")
  Reply(Success, kind=html, body=@utf8.encode(page), policy~)
}

///|
/// A fixed renderer with no workspace data. Only this script runs in the
/// frame. It receives the selected script over a private channel, starts
/// an opaque worker and passes its display requests back for filtering.
fn review_frame() -> Reply raise NoRandomBytes {
  let nonce = new_secret().to_text()
  let policy = [
    "default-src 'none'",
    "sandbox allow-scripts",
    "frame-ancestors 'self'",
    "base-uri 'none'",
    "form-action 'none'",
    "script-src 'nonce-\{nonce}'",
    "worker-src blob:",
    "style-src 'unsafe-inline'",
    "img-src data:",
  ].join("; ")
  let page =
    $|<!doctype html><meta charset="utf-8"><title>Interactive example</title>
    $|<body><script nonce="\{nonce}">
    $|addEventListener("message",function connect(e) {
    $|  if (parent === window || e.source !== parent || e.ports.length !== 1) return;
    $|  removeEventListener("message",connect);
    $|  const port = e.ports[0];
    $|  document.body.innerHTML = e.data.initial;
    $|  const url = URL.createObjectURL(new Blob([e.data.program],{type:"text/javascript"}));
    $|  const worker = new Worker(url);
    $|  URL.revokeObjectURL(url);
    $|  worker.onerror = () => port.postMessage(null);
    $|  worker.onmessage = ev => {
    $|    if (typeof ev.data === "string") port.postMessage(ev.data);
    $|  };
    $|  port.onmessage = ev => {
    $|    const root = document.getElementById("app") || document.body;
    $|    root.innerHTML = ev.data;
    $|    port.postMessage(true);
    $|  };
    $|  for (const type of ["click","change"]) document.addEventListener(type,ev=>{
    $|    const attr = "data-on"+type;
    $|    const target = ev.target.closest("["+attr+"]");
    $|    if (target) worker.postMessage({action:target.getAttribute(attr),value:target.value});
    $|  });
    $|  addEventListener("pagehide",()=>worker.terminate(),{once:true});
    $|});
    $|</script>
  Reply(Success, kind=html, body=@utf8.encode(page), policy~)
}

///|
/// The page that a link opens. It gives the cookie to the browser, keeps the view
/// key in the storage of the origin, and replaces itself with the UI, so that the
/// address has no token.
///
/// A key and a nonce have only the characters of base64url, and a project ID is
/// an RFC 8141 URN containing only lower-case letters, digits, colons and
/// hyphens, so they are safe in the script and in the attribute.
fn entrance_page(
  instance : @app.InstanceName,
  entrance : Entrance,
) -> Reply raise NoRandomBytes {
  let nonce = new_secret().to_text()
  let target = match entrance.project {
    Some(id) => "/#/projects/\{id.to_string()}"
    None => "/"
  }
  // With a browser that keeps nothing, the UI says what to do.
  let page =
    $|<!doctype html>
    $|<html lang="en">
    $|<head>
    $|<meta charset="utf-8">
    $|<title>\{title_of(instance)}</title>
    $|\{icon_link}
    $|</head>
    $|<body>
    $|<noscript>Mission Control needs JavaScript. Turn it on, and open the link again.</noscript>
    $|<script nonce="\{nonce}">
    $|try { localStorage.setItem("mission-control-view-key", "\{entrance.key.to_text()}"); } catch {}
    $|location.replace("\{target}");
    $|</script>
    $|</body>
    $|</html>
    $|
  let policy = [
    "default-src 'none'",
    "script-src 'nonce-\{nonce}'",
    icon_rule,
    closed_rules,
  ].join("; ")
  Reply(
    Success,
    kind=html,
    body=@utf8.encode(page),
    policy~,
    cookie=entrance.cookie,
  )
}

///|
/// The page for a link that works while the server cannot say who the user is.
/// It says what to repair. The reason can have a path or a text of the system.
fn refused_page(
  instance : @app.InstanceName,
  reason : String,
) -> Reply raise NoRandomBytes {
  let nonce = new_secret().to_text()
  let reason = reason
    .replace_all(old="&", new="&amp;")
    .replace_all(old="<", new="&lt;")
    .replace_all(old=">", new="&gt;")
  let page =
    $|<!doctype html>
    $|<html lang="en">
    $|<head>
    $|<meta charset="utf-8">
    $|<meta name="viewport" content="width=device-width, initial-scale=1">
    $|<meta name="mc-build" content="\{@contracts.build_description()}">
    $|<title>\{title_of(instance)}</title>
    $|\{icon_link}
    $|<style nonce="\{nonce}">
    $|:root { color-scheme: light dark; }
    $|body { max-width: 36rem; margin: 4rem auto; padding: 0 1.5rem; font-family: system-ui, sans-serif; line-height: 1.5; }
    $|</style>
    $|</head>
    $|<body>
    $|<h1>Mission Control cannot open this instance</h1>
    $|<p>\{reason}</p>
    $|<p>Then open Mission Control again.</p>
    $|</body>
    $|</html>
    $|
  let policy = [
    "default-src 'none'",
    "style-src 'nonce-\{nonce}'",
    icon_rule,
    closed_rules,
  ].join("; ")
  Reply(Refused, kind=html, body=@utf8.encode(page), policy~)
}

///|
/// The command that issues an 8-digit access code for `instance`.
fn token_command_of(instance : @app.InstanceName) -> String {
  match instance.to_string() {
    "stable" => "mission-control token"
    name => "mission-control token --instance \{name}"
  }
}

///|
/// Why a view gets the page without a session.
priv enum Entry {
  /// The browser has no session, or its link does not work.
  NoSession
  /// The user signed out of this kind of view.
  SignedOut(@app.Surface)
}

///|
/// The reason that the address of a page request names. A view that signed out
/// goes to `/?signed_out=browser` or `/?signed_out=desktop`. The text has no
/// authority: it only selects the words of the page.
fn Entry::of_request(request : Request) -> Entry {
  match (request.query)("signed_out") {
    Some("browser") => SignedOut(Browser)
    Some("desktop") => SignedOut(Desktop)
    _ => NoSession
  }
}

///|
/// The page for a browser with no session, and for a link that does not work.
/// Includes a nonce-gated 8-digit access code entry form that exchanges a code
/// or link token via `POST /session/redeem` on the same origin.
fn no_session_page(
  instance : @app.InstanceName,
  entry : Entry,
) -> Reply raise NoRandomBytes {
  let command = @app.Surface::Browser.open_command(instance)
  let (title, heading, text) = match entry {
    NoSession =>
      (
        title_of(instance),
        "Mission Control",
        "This browser has no session, or the link is too old. To get a new link, run <code>\{command}</code> in a terminal.",
      )
    SignedOut(Browser) =>
      (
        "Signed out · \{title_of(instance)}",
        "You are signed out",
        "To open Mission Control in this browser again, run <code>\{command}</code> in a terminal.",
      )
    SignedOut(Desktop) =>
      (
        "Signed out · \{title_of(instance)}",
        "You are signed out",
        "To open Mission Control again, close this window and start the desktop app.",
      )
  }
  let token_cmd = token_command_of(instance)
  let nonce = new_secret().to_text()
  let page =
    $|<!doctype html>
    $|<html lang="en">
    $|<head>
    $|<meta charset="utf-8">
    $|<meta name="viewport" content="width=device-width, initial-scale=1">
    $|<title>\{title}</title>
    $|\{icon_link}
    $|<style nonce="\{nonce}">
    $|:root { color-scheme: light dark; }
    $|* { box-sizing: border-box; }
    $|body {
    $|  margin: 0;
    $|  min-height: 100vh;
    $|  display: flex;
    $|  align-items: center;
    $|  justify-content: center;
    $|  padding: 1.5rem;
    $|  font-family: system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    $|  background: light-dark(#f8faff, #081124);
    $|  color: light-dark(#0f172a, #e2e8f0);
    $|}
    $|.card {
    $|  width: min(100%, 31rem);
    $|  padding: 1.75rem;
    $|  border-radius: 0.875rem;
    $|  border: 1px solid light-dark(#dbe3f0, #1e293b);
    $|  background: light-dark(#ffffff, #0f172a);
    $|  box-shadow: light-dark(0 10px 30px rgba(15, 23, 42, 0.08), 0 12px 32px rgba(0, 0, 0, 0.4));
    $|  display: flex;
    $|  flex-direction: column;
    $|  gap: 1rem;
    $|}
    $|.head { display: flex; align-items: center; gap: 0.75rem; }
    $|.head img { width: 28px; height: 28px; border-radius: 6px; }
    $|h1 { margin: 0; font-size: 1.25rem; font-weight: 700; }
    $|p { margin: 0; font-size: 0.875rem; line-height: 1.5; color: light-dark(#475569, #94a3b8); }
    $|code {
    $|  padding: 0.125rem 0.375rem;
    $|  border-radius: 0.25rem;
    $|  background: light-dark(#f1f5f9, #1e293b);
    $|  color: light-dark(#0f172a, #f8fafc);
    $|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
    $|  font-size: 0.8125rem;
    $|  overflow-wrap: anywhere;
    $|}
    $|.divider { height: 1px; background: light-dark(#e2e8f0, #1e293b); }
    $|.stack { display: flex; flex-direction: column; gap: 0.875rem; }
    $|.tabs {
    $|  display: inline-flex;
    $|  align-self: center;
    $|  gap: 2px;
    $|  padding: 2px;
    $|  border-radius: 0.5rem;
    $|  border: 1px solid light-dark(#dbe3f0, #1e293b);
    $|  background: light-dark(#f8fafc, #081124);
    $|}
    $|.tab {
    $|  appearance: none;
    $|  border: 0;
    $|  background: transparent;
    $|  color: light-dark(#475569, #94a3b8);
    $|  font: inherit;
    $|  font-size: 0.75rem;
    $|  font-weight: 500;
    $|  padding: 0.3rem 0.75rem;
    $|  border-radius: 0.375rem;
    $|  cursor: pointer;
    $|}
    $|.tab[aria-pressed="true"] {
    $|  background: light-dark(#eef2ff, #1e293b);
    $|  color: light-dark(#4338ca, #c7d2fe);
    $|  font-weight: 600;
    $|}
    $|.otp-row {
    $|  display: flex;
    $|  align-items: center;
    $|  justify-content: center;
    $|  gap: 0.625rem;
    $|}
    $|.otp-group { display: flex; align-items: center; gap: 0.375rem; }
    $|.otp-dash {
    $|  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
    $|  font-size: 1.125rem;
    $|  font-weight: 700;
    $|  color: light-dark(#64748b, #64748b);
    $|  user-select: none;
    $|}
    $|.otp-box {
    $|  width: 2.5rem;
    $|  height: 3rem;
    $|  text-align: center;
    $|  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
    $|  font-size: 1.25rem;
    $|  font-weight: 700;
    $|  border-radius: 0.5rem;
    $|  border: 1.5px solid light-dark(#cbd5e1, #334155);
    $|  background: light-dark(#ffffff, #081124);
    $|  color: light-dark(#0f172a, #f8fafc);
    $|}
    $|.otp-box:focus {
    $|  outline: none;
    $|  border-color: light-dark(#4f46e5, #818cf8);
    $|  box-shadow: 0 0 0 3px light-dark(rgba(79, 70, 229, 0.2), rgba(129, 140, 248, 0.25));
    $|}
    $|.otp-box[data-filled="true"] {
    $|  border-color: light-dark(#6366f1, #818cf8);
    $|  background: light-dark(#eef2ff, rgba(99, 102, 241, 0.14));
    $|}
    $|.raw-input {
    $|  width: 100%;
    $|  height: 2.5rem;
    $|  padding: 0 0.75rem;
    $|  border-radius: 0.5rem;
    $|  border: 1.5px solid light-dark(#cbd5e1, #334155);
    $|  background: light-dark(#ffffff, #081124);
    $|  color: light-dark(#0f172a, #f8fafc);
    $|  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
    $|  font-size: 0.8125rem;
    $|}
    $|.raw-input:focus {
    $|  outline: none;
    $|  border-color: light-dark(#4f46e5, #818cf8);
    $|  box-shadow: 0 0 0 3px light-dark(rgba(79, 70, 229, 0.2), rgba(129, 140, 248, 0.25));
    $|}
    $|.hidden { display: none !important; }
    $|.msg { min-height: 1.25rem; text-align: center; font-size: 0.8125rem; }
    $|.msg.err { color: light-dark(#dc2626, #f87171); font-weight: 500; }
    $|.submit-btn {
    $|  width: 100%;
    $|  height: 2.5rem;
    $|  border: 0;
    $|  border-radius: 0.5rem;
    $|  background: light-dark(#4f46e5, #6366f1);
    $|  color: #ffffff;
    $|  font: inherit;
    $|  font-size: 0.875rem;
    $|  font-weight: 600;
    $|  cursor: pointer;
    $|}
    $|.submit-btn:disabled { opacity: 0.45; cursor: not-allowed; }
    $|@media (max-width: 28rem) {
    $|  .otp-row { gap: 0.375rem; }
    $|  .otp-group { gap: 0.25rem; }
    $|  .otp-box { width: 2rem; height: 2.5rem; font-size: 1.0625rem; }
    $|}
    $|</style>
    $|</head>
    $|<body>
    $|<main class="card">
    $|  <div class="head">
    $|    <img src="\{@ui.icon_url}" alt="">
    $|    <h1>\{heading}</h1>
    $|  </div>
    $|  <p>\{text}</p>
    $|  <div class="divider"></div>
    $|  <p>Or enter an 8-digit access code from <code>\{token_cmd}</code>:</p>
    $|  <form id="reconnect-form" novalidate>
    $|    <div class="stack">
    $|      <div class="tabs" role="group" aria-label="Reconnect input mode">
    $|        <button type="button" class="tab" id="tab-code" aria-pressed="true">Access code</button>
    $|        <button type="button" class="tab" id="tab-raw" aria-pressed="false">Token or link</button>
    $|      </div>
    $|      <div id="code-wrap" class="otp-row" role="group" aria-label="8-digit access code">
    $|        <div class="otp-group">
    $|          <input class="otp-box" id="d0" inputmode="numeric" autocomplete="one-time-code" aria-label="Access code digit 1 of 8" autofocus>
    $|          <input class="otp-box" id="d1" inputmode="numeric" autocomplete="off" aria-label="Access code digit 2 of 8">
    $|          <input class="otp-box" id="d2" inputmode="numeric" autocomplete="off" aria-label="Access code digit 3 of 8">
    $|          <input class="otp-box" id="d3" inputmode="numeric" autocomplete="off" aria-label="Access code digit 4 of 8">
    $|        </div>
    $|        <span class="otp-dash" aria-hidden="true">—</span>
    $|        <div class="otp-group">
    $|          <input class="otp-box" id="d4" inputmode="numeric" autocomplete="off" aria-label="Access code digit 5 of 8">
    $|          <input class="otp-box" id="d5" inputmode="numeric" autocomplete="off" aria-label="Access code digit 6 of 8">
    $|          <input class="otp-box" id="d6" inputmode="numeric" autocomplete="off" aria-label="Access code digit 7 of 8">
    $|          <input class="otp-box" id="d7" inputmode="numeric" autocomplete="off" aria-label="Access code digit 8 of 8">
    $|        </div>
    $|      </div>
    $|      <div id="raw-wrap" class="hidden">
    $|        <input class="raw-input" id="raw-token" autocomplete="off" spellcheck="false" autocapitalize="off" aria-label="Access token or launch link" placeholder="Access token or http://127.0.0.1:…/?access_token=…">
    $|      </div>
    $|      <p id="status-msg" class="msg" role="alert">Tip: paste the 8-digit code directly into the first box.</p>
    $|      <button type="submit" id="submit-btn" class="submit-btn" disabled>Reconnect</button>
    $|    </div>
    $|  </form>
    $|</main>
    $|<script nonce="\{nonce}">
    $|(() => {
    $|  const boxes = [0,1,2,3,4,5,6,7].map(i => document.getElementById("d" + i));
    $|  const tabCode = document.getElementById("tab-code");
    $|  const tabRaw = document.getElementById("tab-raw");
    $|  const codeWrap = document.getElementById("code-wrap");
    $|  const rawWrap = document.getElementById("raw-wrap");
    $|  const rawInput = document.getElementById("raw-token");
    $|  const msg = document.getElementById("status-msg");
    $|  const btn = document.getElementById("submit-btn");
    $|  const form = document.getElementById("reconnect-form");
    $|  let mode = "code";
    $|  let busy = false;
    $|  const digits = () => boxes.map(b => b.value);
    $|  const looksRaw = (s) => {
    $|    const t = s.trim();
    $|    return t.startsWith("http://") || t.startsWith("https://") || t.includes("access_token=") || /[a-zA-Z_]/.test(t);
    $|  };
    $|  const setMsg = (text, isErr) => {
    $|    msg.textContent = text;
    $|    msg.className = isErr ? "msg err" : "msg";
    $|  };
    $|  const sync = () => {
    $|    boxes.forEach(b => b.setAttribute("data-filled", b.value ? "true" : "false"));
    $|    const ready = mode === "code"
    $|      ? digits().every(v => /^[0-9]$/.test(v))
    $|      : rawInput.value.trim().length > 0;
    $|    btn.disabled = busy || !ready;
    $|    btn.textContent = busy ? "Reconnecting…" : "Reconnect";
    $|  };
    $|  const setMode = (next) => {
    $|    mode = next;
    $|    tabCode.setAttribute("aria-pressed", next === "code" ? "true" : "false");
    $|    tabRaw.setAttribute("aria-pressed", next === "raw" ? "true" : "false");
    $|    codeWrap.classList.toggle("hidden", next !== "code");
    $|    rawWrap.classList.toggle("hidden", next !== "raw");
    $|    setMsg(next === "code"
    $|      ? "Tip: paste the 8-digit code directly into the first box."
    $|      : "Paste an access token or full http://127.0.0.1:…/?access_token=… link.", false);
    $|    sync();
    $|    (next === "code" ? boxes[0] : rawInput).focus();
    $|  };
    $|  tabCode.addEventListener("click", () => { if (!busy) setMode("code"); });
    $|  tabRaw.addEventListener("click", () => { if (!busy) setMode("raw"); });
    $|  boxes.forEach((box, idx) => {
    $|    box.addEventListener("input", () => {
    $|      const val = box.value;
    $|      if (looksRaw(val)) {
    $|        box.value = "";
    $|        rawInput.value = val.trim();
    $|        setMode("raw");
    $|        return;
    $|      }
    $|      const nums = val.replace(/[^0-9]/g, "").split("");
    $|      if (nums.length === 0) {
    $|        box.value = "";
    $|      } else if (nums.length === 1) {
    $|        box.value = nums[0];
    $|        if (idx < 7) boxes[idx + 1].focus();
    $|      } else {
    $|        const start = nums.length >= 8 ? 0 : idx;
    $|        let last = start;
    $|        for (let i = 0; i < nums.length && start + i < 8; i++) {
    $|          boxes[start + i].value = nums[i];
    $|          last = start + i;
    $|        }
    $|        boxes[Math.min(last + 1, 7)].focus();
    $|      }
    $|      setMsg("Tip: paste the 8-digit code directly into the first box.", false);
    $|      sync();
    $|    });
    $|    box.addEventListener("keydown", (e) => {
    $|      if (e.key === "Backspace") {
    $|        e.preventDefault();
    $|        if (box.value) {
    $|          box.value = "";
    $|        } else if (idx > 0) {
    $|          boxes[idx - 1].value = "";
    $|          boxes[idx - 1].focus();
    $|        }
    $|        sync();
    $|      } else if (e.key === "ArrowLeft" && idx > 0) {
    $|        e.preventDefault();
    $|        boxes[idx - 1].focus();
    $|      } else if (e.key === "ArrowRight" && idx < 7) {
    $|        e.preventDefault();
    $|        boxes[idx + 1].focus();
    $|      }
    $|    });
    $|  });
    $|  rawInput.addEventListener("input", () => {
    $|    setMsg("Paste an access token or full http://127.0.0.1:…/?access_token=… link.", false);
    $|    sync();
    $|  });
    $|  form.addEventListener("submit", async (e) => {
    $|    e.preventDefault();
    $|    if (busy) return;
    $|    let token = "";
    $|    if (mode === "code") {
    $|      const d = digits();
    $|      if (!d.every(v => /^[0-9]$/.test(v))) return;
    $|      token = d.slice(0, 4).join("") + "-" + d.slice(4).join("");
    $|    } else {
    $|      const raw = rawInput.value.trim();
    $|      if (!raw) return;
    $|      if (raw.startsWith("http://127.0.0.1:") || raw.startsWith("http://localhost:")) {
    $|        try {
    $|          const u = new URL(raw);
    $|          const isLoopback =
    $|            u.protocol === "http:" &&
    $|            (u.hostname === "127.0.0.1" || u.hostname === "localhost") &&
    $|            u.username === "" &&
    $|            u.password === "" &&
    $|            u.port !== "";
    $|          if (isLoopback) {
    $|            const q = u.searchParams.get("access_token");
    $|            if (u.origin === location.origin && q) {
    $|              token = q;
    $|            } else {
    $|              location.assign(u.href);
    $|              return;
    $|            }
    $|          } else {
    $|            token = raw;
    $|          }
    $|        } catch {
    $|          token = raw;
    $|        }
    $|      } else {
    $|        token = raw;
    $|      }
    $|    }
    $|    busy = true;
    $|    sync();
    $|    try {
    $|      const res = await fetch("/session/redeem", {
    $|        method: "POST",
    $|        credentials: "same-origin",
    $|        headers: { "X-Mission-Control-Token": token },
    $|      });
    $|      let data = null;
    $|      try { data = await res.json(); } catch {}
    $|      if (res.ok && data && typeof data.key === "string" && data.key.length > 0) {
    $|        try { localStorage.setItem("mission-control-view-key", data.key); } catch {}
    $|        if (location.pathname === "/" && location.search === "") {
    $|          location.reload();
    $|        } else {
    $|          location.replace("/" + (location.hash || ""));
    $|        }
    $|        return;
    $|      }
    $|      setMsg((data && data.error) || ("Could not reconnect (HTTP " + res.status + ")."), true);
    $|    } catch {
    $|      setMsg("Could not reach Mission Control at this address.", true);
    $|    } finally {
    $|      busy = false;
    $|      sync();
    $|    }
    $|  });
    $|  sync();
    $|})();
    $|</script>
    $|</body>
    $|</html>
    $|
  let policy = [
    "default-src 'none'",
    "script-src 'nonce-\{nonce}'",
    "style-src 'nonce-\{nonce}'",
    "connect-src 'self'",
    icon_rule,
    closed_rules,
  ].join("; ")
  Reply(Forbidden, kind=html, body=@utf8.encode(page), policy~)
}
