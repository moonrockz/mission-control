///|
fn usage_label(usage : @app.ClaudeMethod) -> String {
  match usage {
    ApiKey => "API key"
    Subscription => "Subscription"
    ExistingConnection => "Existing Claude Code connection"
  }
}

///|
fn valid_connection(usage : @app.ClaudeMethod, guided : Bool) -> Bool {
  match usage {
    Subscription => guided
    ApiKey => !guided
    ExistingConnection => true
  }
}

///|
let trusted_session = "Use only a trusted external session. Confirm the environment, provider, region and model with your administrator. Mission Control cannot verify external permissions or billing."

///|
let existing_usage : String = "Use existing Claude Code connection · Check configuration to see whether the server can send isolated requests or you need to run a handoff yourself. " +
  trusted_session

///|
let assist_unavailable = "No read-only provider is available. Check mission-control config claude or continue manually."

///|
fn assist_problem(failure : LaunchFailure) -> String {
  match failure {
    Refused(reason) =>
      match @app.safe_assist_failure(reason) {
        Some(message) => message + " Check mission-control config claude."
        None => assist_unavailable
      }
    _ => assist_unavailable
  }
}

///|
let api_usage = "API key · Server credentials only. A configured key does not confirm access, credit or a charge. Check usage and limits in Claude Console."

///|
let usage_details = "No automatic switch. A limit error (429) alone cannot establish your balance. For a rejected key, check your organization and key in Claude Console. For billing errors, check payment settings. If isolation is unavailable, check provider policy. For connection errors, check the network and retry."

///|
let external_usage = "Subscription · External Claude Code session. Run claude auth status --text in the same terminal and environment you will use. An API key can override your subscription. Resolve mixed credentials or sign in there first. Check plan limits in Claude Code. Never paste a key, login output or token. Mission Control cannot verify external permissions, login or billing."

///|
/// Export only after an explicit choice and a fresh access check. Read one
/// bounded line directly so a malformed or oversized return keeps the draft.
async fn Host::guided_response(
  self : Host,
  usage : @app.ClaudeMethod,
  packet : String,
  fresh : async () -> Bool noraise,
) -> String? noraise {
  guard self.read_stdin_line is Some(read) else { return None }
  (self.write)(
    Stdout(
      (if usage is ExistingConnection {
        trusted_session
      } else {
        "Confirm the login in the same Claude Code environment before proceeding. External permissions and billing are unverified."
      }) +
      " Never paste credentials.",
    ),
  )
  (self.write)(Stdout("Reveal the request for the selected sources? [yes/No]"))
  guard (read() catch { _ => None }) is Some(Line(answer)) &&
    answer.trim().to_owned().to_lower() == "yes" &&
    fresh() else {
    return None
  }
  (self.write)(
    Stdout(
      "Review the request below. Run it yourself in Claude Code only if you approve.",
    ),
  )
  (self.write)(Stdout(packet))
  (self.write)(
    Stdout("Paste the one-line JSON response, or press Enter to cancel."),
  )
  match (read() catch { _ => None }) {
    Some(Line(text)) if !text.trim().is_empty() && fresh() => Some(text)
    Some(Oversized) => {
      (self.write)(
        Stdout(
          "Return too long. Request a shorter response. Your edits are unchanged.",
        ),
      )
      None
    }
    _ => None
  }
}

///|
let bad_return = "The return does not match this request. Review the sources and try again. Your draft is unchanged."
