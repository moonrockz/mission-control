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
    "style-src 'self' 'unsafe-inline'",
    "connect-src 'self' ws://127.0.0.1:\{port.to_int()}",
    icon_rule,
    closed_rules,
  ].join("; ")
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
/// The page for a browser with no session, and for a link that does not work.
fn no_session_page(instance : @app.InstanceName) -> Reply {
  let command = @app.Surface::Browser.open_command(instance)
  let page =
    $|<!doctype html>
    $|<html lang="en">
    $|<head>
    $|<meta charset="utf-8">
    $|<title>\{title_of(instance)}</title>
    $|\{icon_link}
    $|</head>
    $|<body>
    $|<h1>Mission Control</h1>
    $|<p>This browser has no session, or the link is too old. To get a new link, run <code>\{command}</code> in a terminal.</p>
    $|</body>
    $|</html>
    $|
  let policy = ["default-src 'none'", icon_rule, closed_rules].join("; ")
  Reply(Forbidden, kind=html, body=@utf8.encode(page), policy~)
}
