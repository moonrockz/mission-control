// Shared pure agent provider brand marks and friendly model labels used by
// both `apps/web/agents` and `apps/web/products` without cross-feature imports.

///|
/// Returns the display name for a built-in or custom agent provider ID.
pub fn agent_provider_name(id : String) -> String {
  match id {
    "claude" => "Claude Code"
    "codex" => "Codex"
    "" => "Select agent"
    _ => id
  }
}

///|
/// Renders the shared provider brand mark (Claude Code, OpenAI, or generic bot)
/// alongside the provider's display name.
pub fn agent_provider_mark(id : String) -> @html.Html {
  @html.span(
    class="mc-agent-brand",
    attrs=@html.Attrs::build().data_set("agent-brand", id),
    [
      @assets.decorative_icon(
        match id {
          "claude" => ClaudeCode
          "codex" => OpenAI
          _ => Bot
        },
      ),
      @html.span(agent_provider_name(id)),
    ],
  )
}

///|
/// Formats known model identifiers into compact UI labels, falling back to the
/// raw model identifier for unknown or custom models.
pub fn agent_model_label(id : String) -> String {
  match id {
    "claude-sonnet-4-6" => "Sonnet 4.6"
    "claude-opus-4-6" => "Opus 4.6"
    "gpt-5.4" => "GPT-5.4"
    "gpt-5.3-codex" => "GPT-5.3 Codex"
    _ => id
  }
}
