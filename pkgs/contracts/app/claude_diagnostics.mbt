///|
/// A local diagnostic draft contains only allowlisted client and host details.
#derive(Eq, Debug)
pub(all) enum ClaudeSurface {
  Terminal
  Web
  Desktop
}

///|
#derive(Eq, Debug)
pub(all) enum ClaudeStage {
  Configuration
  AgentFirstTurn
  AgentFollowup
  AssistSetup
  IssueAssistance
  GuidedHandoff
}

///|
#derive(Eq, Debug)
pub(all) enum ClaudeReason {
  Unavailable
  Refused
  Cancelled
  TimedOut
  InvalidResponse
  Other
}

///|
/// The transport can refuse a request with arbitrary text, including raw
/// provider output. Recognize only complete, known recovery notices.
pub fn safe_assist_failure(text : String) -> String? {
  match text {
    "The server has no Anthropic API key. Check its environment. You can continue manually."
    | "The server specifies an unsupported Anthropic endpoint. You can continue manually."
    | "Check the trusted read-only Claude Code configuration. You can continue manually."
    | "This host has managed policy or the server cannot verify its absence. You can continue manually."
    | "The server could not prepare a private folder outside the project. You can continue manually."
    | "Install native Claude Code outside the repository. Assistance requires all tools disabled. You can continue manually."
    | "Check that native Claude Code supports disabling tools, discovery and session storage. You can continue manually."
    | "Request cancelled. You can continue manually."
    | "The provider timed out. Check the sources before you try again. You can continue manually."
    | "Claude Code rejected the API credential. Check the server environment. You can continue manually."
    | "Claude Code reported a connection failure. Check network access. You can continue manually."
    | "Claude Code reported a rate limit. Try again later. You can continue manually."
    | "Claude Code reported a billing problem. Check the API account. You can continue manually."
    | "The provider returned no usable answer. You can continue manually."
    | "Claude Code could not finish the request. You can continue manually."
    | "Check conflicting routes in Claude Code settings. No request was sent."
    | "The connection changed. Review the sources again."
    | "The issue, sources or connection changed. Review them again."
    | "Setup changed. Check the sources again."
    | "Check the selected evidence and retry or continue manually."
    | "Check the connection in Claude Code settings."
    | "No usable answer. Continue manually."
    | "Cancel the previous request first."
    | "Bedrock request failed. Check AWS session validity, IAM access, model and region in Claude Code settings."
    | "Use the reviewed external transfer for this connection."
    | "No usable answer. Try again or continue manually."
    | "Choose fewer sources and try again."
    | "No suggestions for these sources. Try another source or continue manually."
    | "Some suggestions did not match the selected sources." => Some(text)
    _ => None
  }
}

///|
/// Free text, provider output, configuration and environment values never
/// enter the feedback summary. Codes describe the user's observations.
pub fn claude_diagnostics(
  host : String,
  surface : ClaudeSurface,
  stage : ClaudeStage,
  reason : ClaudeReason,
) -> String {
  let platform = match host {
    "Linux" | "Windows" | "WSL" | "macOS" => host
    _ => "Unknown"
  }
  let client = match surface {
    Terminal => "CLI"
    Web => "web"
    Desktop => "desktop"
  }
  let (step, expected) = match stage {
    Configuration => ("configuration", "Local check reports readiness")
    AgentFirstTurn => ("agent_first_turn", "Agent answers the first request")
    AgentFollowup => ("agent_followup", "Agent continues the same session")
    AssistSetup => ("assist_setup", "Setup suggestions open for review")
    IssueAssistance => ("issue_assistance", "Issue suggestions open for review")
    GuidedHandoff => ("guided_handoff", "Returned suggestions open for review")
  }
  let observed = match reason {
    Unavailable => "unavailable"
    Refused => "refused"
    Cancelled => "cancelled"
    TimedOut => "timed_out"
    InvalidResponse => "invalid_response"
    Other => "other"
  }
  "Mission Control · " +
  @contracts.version().to_string() +
  "\nProvider host · " +
  platform +
  "\nSurface · " +
  client +
  "\nStage · " +
  step +
  "\nExpected · " +
  expected +
  "\nObserved · " +
  observed
}
