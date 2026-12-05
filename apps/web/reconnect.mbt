// Pure state machine and browser redemption helpers for the floating
// Reconnect dialog (GitHub-style 8-digit segmented code entry + raw token/link).

///|
/// Input mode inside the floating Reconnect dialog.
#derive(Eq, Debug)
pub(all) enum ReconnectMode {
  /// GitHub-style 8-digit segmented boxes (`XXXX-XXXX`).
  CodeBoxes
  /// Raw access token or full launch link paste field.
  RawToken
}

///|
pub extend ReconnectMode with Eq::{equal, not_equal}

///|
pub extend ReconnectMode with @debug.Debug::{to_repr}

///|
/// Submission lifecycle of the Reconnect dialog.
#derive(Eq, Debug)
pub(all) enum ReconnectState {
  Idle
  Submitting
  Failed(String)
}

///|
pub extend ReconnectState with Eq::{equal, not_equal}

///|
pub extend ReconnectState with @debug.Debug::{to_repr}

///|
/// Validated local loopback HTTP launch URL (`http://127.0.0.1:<port>...` or
/// `http://localhost:<port>...`) with no userinfo or control characters.
#derive(Eq, Debug)
pub struct LocalLaunchUrl {
  priv url : String
}

///|
pub extend LocalLaunchUrl with Eq::{equal, not_equal}

///|
pub extend LocalLaunchUrl with @debug.Debug::{to_repr}

///|
/// Parses a local loopback Mission Control HTTP URL, rejecting userinfo (`@`),
/// non-loopback hosts, invalid ports, whitespace, and control characters.
pub fn LocalLaunchUrl::parse(raw : String) -> LocalLaunchUrl? {
  let trimmed = raw.trim().to_owned()
  let after_host = match trimmed.strip_prefix("http://127.0.0.1:") {
    Some(rest) => rest.to_owned()
    None =>
      match trimmed.strip_prefix("http://localhost:") {
        Some(rest) => rest.to_owned()
        None => return None
      }
  }
  for ch in trimmed {
    let cp = ch.to_int()
    if cp <= 0x20 || cp == 0x7f {
      return None
    }
  }
  let chars = after_host.to_array()
  let mut i = 0
  let mut port = 0
  while i < chars.length() && chars[i] is ('0'..<='9') {
    port = port * 10 + (chars[i].to_int() - '0'.to_int())
    if port > 65535 {
      return None
    }
    i = i + 1
  }
  guard i > 0 && port >= 1 && port <= 65535 else { return None }
  // The authority must terminate right after the numeric port — never `@` (userinfo).
  if i < chars.length() {
    let delim = chars[i]
    guard delim == '/' || delim == '?' || delim == '#' else { return None }
  }
  Some({ url: trimmed, })
}

///|
/// Returns the validated loopback launch URL string.
pub fn LocalLaunchUrl::as_str(self : LocalLaunchUrl) -> String {
  self.url
}

///|
/// Immutable draft state for the floating Reconnect dialog. Fields are private
/// so `digits` always holds exactly 8 single-digit slots.
#derive(Eq, Debug)
pub struct ReconnectDraft {
  priv mode : ReconnectMode
  priv digits : ReadOnlyArray[String]
  priv raw_token : String
  priv state : ReconnectState
}

///|
pub extend ReconnectDraft with Eq::{equal, not_equal}

///|
pub extend ReconnectDraft with @debug.Debug::{to_repr}

///|
/// Parsed submission action derived from a `ReconnectDraft`.
#derive(Eq, Debug)
pub(all) enum ReconnectSubmission {
  /// Exchange an 8-digit access code or raw link token on the current origin.
  RedeemOnOrigin(String)
  /// Navigate directly to a validated localhost launch URL on another port.
  NavigateToLocalUrl(LocalLaunchUrl)
}

///|
pub extend ReconnectSubmission with Eq::{equal, not_equal}

///|
pub extend ReconnectSubmission with @debug.Debug::{to_repr}

///|
/// Creates an empty reconnect draft positioned in 8-digit code mode.
pub fn ReconnectDraft::empty() -> ReconnectDraft {
  {
    mode: CodeBoxes,
    digits: ["", "", "", "", "", "", "", ""],
    raw_token: "",
    state: Idle,
  }
}

///|
/// Returns the active input mode (`CodeBoxes` or `RawToken`).
pub fn ReconnectDraft::mode(self : ReconnectDraft) -> ReconnectMode {
  self.mode
}

///|
/// Returns the eight digit slots (`""` or `"0"`..`"9"`).
pub fn ReconnectDraft::digits(self : ReconnectDraft) -> ReadOnlyArray[String] {
  self.digits
}

///|
/// Returns the raw token or link text entered in `RawToken` mode.
pub fn ReconnectDraft::raw_token(self : ReconnectDraft) -> String {
  self.raw_token
}

///|
/// Returns the current submission lifecycle state.
pub fn ReconnectDraft::state(self : ReconnectDraft) -> ReconnectState {
  self.state
}

///|
/// Switches the draft input mode and clears any prior failure state.
pub fn ReconnectDraft::with_mode(
  self : ReconnectDraft,
  mode : ReconnectMode,
) -> ReconnectDraft {
  { ..self, mode, state: Idle, }
}

///|
/// Updates the raw token text and clears any prior failure state.
pub fn ReconnectDraft::with_raw_token(
  self : ReconnectDraft,
  raw_token : String,
) -> ReconnectDraft {
  { ..self, raw_token, state: Idle, }
}

///|
/// Updates the submission lifecycle state.
pub fn ReconnectDraft::with_state(
  self : ReconnectDraft,
  state : ReconnectState,
) -> ReconnectDraft {
  { ..self, state, }
}

///|
/// Returns the element ID for one segmented digit box (`0`..`7`).
fn reconnect_digit_id(index : Int32) -> String {
  "reconnect-digit-\{index}"
}

///|
/// Element ID for the raw access token / link input field.
let reconnect_raw_input_id : String = "reconnect-raw-token"

///|
/// CLI command that generates and copies a reconnect code for `instance`.
fn token_command(instance : @app.InstanceName) -> String {
  match instance.to_string() {
    "stable" => "mission-control token"
    name => "mission-control token --instance \{name}"
  }
}

///|
/// Returns `true` when pasted text looks like a launch link or an alphanumeric
/// base64url access token rather than an 8-digit code.
fn looks_like_raw_token(text : String) -> Bool {
  let trimmed = text.trim()
  if trimmed.has_prefix("http://") ||
    trimmed.has_prefix("https://") ||
    trimmed.contains("access_token=") {
    return true
  }
  for ch in trimmed {
    if ch is ('a'..<='z' | 'A'..<='Z' | '_') {
      return true
    }
  }
  false
}

///|
/// Extracts ASCII digits from `text` in order.
fn extract_digits(text : String) -> Array[String] {
  let out : Array[String] = []
  for ch in text {
    if ch is ('0'..<='9') {
      out.push(ch.to_string())
    }
  }
  out
}

///|
/// Returns `true` when `slot` contains exactly one ASCII digit (`'0'`..`'9'`).
fn is_single_ascii_digit(slot : String) -> Bool {
  let chars = slot.to_array()
  chars.length() == 1 && chars[0] is ('0'..<='9')
}

///|
/// Applies typed or pasted input at digit box `index` (`0`..`7`), returning the
/// updated draft and the optional digit box index to focus next.
pub fn ReconnectDraft::with_digit_input(
  self : ReconnectDraft,
  index : Int32,
  text : String,
) -> (ReconnectDraft, Int32?) {
  guard index >= 0 && index < 8 else { (self, None) }
  if looks_like_raw_token(text) {
    return (
      {
        ..self,
        mode: RawToken,
        raw_token: text.trim().to_owned(),
        state: Idle,
      },
      None,
    )
  }
  let slots : Array[String] = self.digits.iter().collect()
  let incoming = extract_digits(text)
  if incoming.is_empty() {
    slots[index] = ""
    return (
      { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
      None,
    )
  }
  if incoming.length() == 1 {
    slots[index] = incoming[0]
    let next_focus : Int32? = if index < 7 { Some(index + 1) } else { None }
    return (
      { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
      next_focus,
    )
  }
  // Typing a new digit into a box that already holds one produces 2 digits;
  // replace that single slot with the newly typed digit and advance.
  if incoming.length() == 2 && !slots[index].is_empty() {
    let existing = slots[index]
    let replaced : String? = if incoming[0] == existing {
      Some(incoming[1])
    } else if incoming[1] == existing {
      Some(incoming[0])
    } else {
      None
    }
    if replaced is Some(digit) {
      slots[index] = digit
      let next_focus : Int32? = if index < 7 { Some(index + 1) } else { None }
      return (
        { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
        next_focus,
      )
    }
  }
  // Multi-digit paste: fill from box 0 when a full 8-digit code is pasted,
  // otherwise fill starting from `index`.
  let start = if incoming.length() >= 8 { 0 } else { index }
  let mut last_filled = start
  for i = 0; i < incoming.length() && start + i < 8; i = i + 1 {
    slots[start + i] = incoming[i]
    last_filled = start + i
  }
  let next_focus : Int32? = if last_filled < 7 {
    Some(last_filled + 1)
  } else {
    Some(7)
  }
  (
    { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
    next_focus,
  )
}

///|
/// Applies Backspace on digit box `index`, clearing the current box if filled
/// or stepping back and clearing the previous box when already empty.
pub fn ReconnectDraft::with_backspace(
  self : ReconnectDraft,
  index : Int32,
) -> (ReconnectDraft, Int32?) {
  guard index >= 0 && index < 8 else { (self, None) }
  let slots : Array[String] = self.digits.iter().collect()
  if !slots[index].is_empty() {
    slots[index] = ""
    return (
      { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
      Some(index),
    )
  }
  if index > 0 {
    slots[index - 1] = ""
    return (
      { ..self, digits: ReadOnlyArray::from_array(slots), state: Idle, },
      Some(index - 1),
    )
  }
  (self, None)
}

///|
/// Returns the formatted `XXXX-XXXX` code when all 8 boxes contain ASCII digits.
pub fn ReconnectDraft::formatted_code(self : ReconnectDraft) -> String? {
  guard self.digits.length() == 8 else { return None }
  let buf = StringBuilder()
  for i = 0; i < 8; i = i + 1 {
    let slot = self.digits[i]
    guard is_single_ascii_digit(slot) else { return None }
    if i == 4 {
      buf.write_char('-')
    }
    buf.write_string(slot)
  }
  Some(buf.to_string())
}

///|
/// Extracts the `access_token` query value from a launch URL if present.
fn extract_query_access_token(url : String) -> String? {
  let no_hash = match url.split_once("#") {
    Some((before, _)) => before.to_owned()
    None => url
  }
  let query = match no_hash.split_once("?") {
    Some((_, q)) => q.to_owned()
    None => return None
  }
  for part in query.split("&") {
    match part.split_once("=") {
      Some((k, v)) if k == "access_token" && !v.is_empty() =>
        return Some(v.to_owned())
      _ => ()
    }
  }
  None
}

///|
/// Resolves the draft into a concrete redemption action, or `None` when
/// incomplete.
pub fn ReconnectDraft::submission(
  self : ReconnectDraft,
  current_origin : String,
) -> ReconnectSubmission? {
  match self.mode {
    CodeBoxes => self.formatted_code().map(code => RedeemOnOrigin(code))
    RawToken => {
      let trimmed = self.raw_token.trim().to_owned()
      guard !trimmed.is_empty() else { return None }
      match LocalLaunchUrl::parse(trimmed) {
        Some(local_url) =>
          if !current_origin.is_empty() &&
            (
              local_url.as_str() == current_origin ||
              local_url.as_str().has_prefix(current_origin + "/") ||
              local_url.as_str().has_prefix(current_origin + "?") ||
              local_url.as_str().has_prefix(current_origin + "#")
            ) {
            match extract_query_access_token(local_url.as_str()) {
              Some(tok) => Some(RedeemOnOrigin(tok))
              None => Some(NavigateToLocalUrl(local_url))
            }
          } else {
            Some(NavigateToLocalUrl(local_url))
          }
        None => Some(RedeemOnOrigin(trimmed))
      }
    }
  }
}

///|
/// Redeems an access code or token against `POST /session/redeem`, storing the
/// returned view key and reloading the current tab on success.
extern "js" fn redeem_token_js(
  token : String,
  on_error : (String) -> Unit,
) -> Unit =
  #| (token, onError) => {
  #|   fetch("/session/redeem", {
  #|     method: "POST",
  #|     credentials: "same-origin",
  #|     headers: { "X-Mission-Control-Token": token },
  #|   })
  #|     .then(async (res) => {
  #|       let data = null;
  #|       try { data = await res.json(); } catch {}
  #|       if (res.ok && data && typeof data.key === "string" && data.key.length > 0) {
  #|         try { localStorage.setItem("mission-control-view-key", data.key); } catch {}
  #|         location.reload();
  #|         return;
  #|       }
  #|       const msg = (data && typeof data.error === "string" && data.error.length > 0)
  #|         ? data.error
  #|         : "Could not reconnect (HTTP " + res.status + ").";
  #|       onError(msg);
  #|     })
  #|     .catch(() => {
  #|       onError("Could not reach Mission Control at this address. Make sure the server is running, or paste a full launch link.");
  #|     });
  #| }

///|
/// Navigates the tab to a validated local loopback Mission Control launch URL.
extern "js" fn navigate_to_url_js(url : String) -> Unit =
  #| (url) => { location.assign(url); }
