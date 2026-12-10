///|
/// An agent tool that the factory bundle can serve, in the order of the table of the factory-bundle
/// spec. The lock records the ids in this order.
#derive(Eq, Debug)
pub(all) enum Agent {
  Claude
  Codex
  Cursor
  GithubCopilot
  Gemini
  Grok
  Opencode
  Antigravity
  Muse
}

///|
/// Each agent tool, in table order.
pub fn Agent::all() -> Array[Agent] {
  [
    Claude,
    Codex,
    Cursor,
    GithubCopilot,
    Gemini,
    Grok,
    Opencode,
    Antigravity,
    Muse,
  ]
}

///|
/// The id of the agent tool in `--agents` and in the lock.
pub fn Agent::id(self : Agent) -> String {
  match self {
    Claude => "claude"
    Codex => "codex"
    Cursor => "cursor"
    GithubCopilot => "github-copilot"
    Gemini => "gemini"
    Grok => "grok"
    Opencode => "opencode"
    Antigravity => "antigravity"
    Muse => "muse"
  }
}

///|
/// The agent tool with this id, or `None` for an unknown id.
pub fn Agent::parse(id : String) -> Agent? {
  Agent::all().iter().find_first(agent => agent.id() == id)
}

///|
/// The folder of the wrappers of the agent tool. Codex, Antigravity and Muse read
/// `.agents/skills/` and get no wrapper.
pub fn Agent::wrapper_folder(self : Agent) -> String? {
  match self {
    Claude => Some(".claude")
    Cursor => Some(".cursor")
    GithubCopilot => Some(".github")
    Gemini => Some(".gemini")
    Grok => Some(".grok")
    Opencode => Some(".opencode")
    Codex | Antigravity | Muse => None
  }
}

///|
/// The path of the wrapper of `skill` for the agent tool, if it has one.
pub fn Agent::wrapper_path(self : Agent, skill : String) -> String? {
  self.wrapper_folder().map(folder => "\{folder}/skills/\{skill}/SKILL.md")
}

///|
/// Why a value of `--agents` is not a selection.
pub(all) suberror AgentListError {
  /// The value is empty, has an empty item, names an id two times, or has `all` with a different
  /// item.
  InvalidAgentList(String)
  /// An item is not an agent id of this tool version.
  UnknownAgent(String)
}

///|
/// A message that names the invalid agent list or unknown agent id.
pub fn AgentListError::message(self : AgentListError) -> String {
  match self {
    InvalidAgentList(value) => "invalid agent list '\{value}'"
    UnknownAgent(id) => "unknown agent '\{id}'"
  }
}

///|
/// Parse the value of `--agents`: the word `all` alone, or agent ids joined with commas. The
/// result is in table order, whatever the order of the list, so that the lock is a function of the
/// set of ids.
pub fn parse_agents(value : String) -> Array[Agent] raise AgentListError {
  let items = value.split(",").map(item => item.to_owned()).collect()
  guard value != "" &&
    !items.contains("") &&
    !(items.contains("all") && items.length() > 1) else {
    raise InvalidAgentList(value)
  }
  for i, item in items {
    if items[i + 1:].contains(item) {
      raise InvalidAgentList(value)
    }
  }
  if items == ["all"] {
    return Agent::all()
  }
  let selected = []
  for item in items {
    guard Agent::parse(item) is Some(agent) else { raise UnknownAgent(item) }
    selected.push(agent)
  }
  Agent::all().filter(agent => selected.contains(agent))
}
