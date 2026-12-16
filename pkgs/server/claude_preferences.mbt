///|
/// A read checks only saved settings and local route selectors. It must never
/// start Claude Code. Only a deliberate check can run the isolated probe.
async fn App::claude_preferences(
  self : App,
  action : @app.ClaudePreferenceAction,
) -> @app.ClaudePreferences raise Refusal {
  let host = ClaudePreferenceHost(self.assist_host_label(), self.host_env)
  let (state, route) = self.claude_preference_record(host, action)
  let binding = claude_binding(route)
  // Two saved profiles may use the same method with different route bindings.
  let shared = match action {
    CheckAccount => true
    CheckMethod(ExistingConnection) =>
      state.override_method is None &&
      (
        state.account_default is Some(ExistingConnection) ||
        route is Ok({ shared: true, .. })
      )
    _ => state.override_method is None
  }
  let active = if shared { state.file.account } else { state.file.assist }
  let usage = match (state.override_method, state.account_default, binding) {
    (Some(choice), _, _) | (_, Some(choice), _) => Some(choice)
    (None, None, Some(_)) if route is Ok({ shared: true, .. }) =>
      Some(@app.ClaudeMethod::ExistingConnection)
    _ => None
  }
  let requested = match action {
    CheckAccount => state.account_default
    CheckMethod(choice) => Some(choice)
    _ => usage
  }
  let (available, guided, notice) = match requested {
    None =>
      (
        false, false, "No supported connection detected. Review Claude Code settings or continue manually.",
      )
    Some(ExistingConnection) =>
      match route {
        Err(reason) => (false, false, reason)
        Ok(value) if shared && !value.shared =>
          (
            false, false, "The trusted Claude Code launcher does not share this Amazon Bedrock route. Check the approved AWS environment settings with your administrator or continue manually.",
          )
        Ok(value) if active is Some(saved) &&
          saved.id == state.scope.profile_id(ExistingConnection) &&
          saved.route != Some(value.binding) =>
          (
            false, false, "The Amazon Bedrock connection changed. Review the provider, region and model in Settings and save the connection again.",
          )
        Ok(value) if !value.guided && action is (CheckMethod(_) | CheckAccount) =>
          match
            self.restricted_assist_result(
              None,
              ActiveAgentTurn::new(),
              None,
              () => (),
              existing=true,
            ) {
            Ok(_) => (true, false, value.notice())
            Err(problem) =>
              (
                false,
                false,
                "Amazon Bedrock · " + value.region + ". " + problem.notice(),
              )
          }
        Ok(value) => (true, value.guided, value.notice())
      }
    Some(Subscription) if !(action is (CheckMethod(_) | CheckAccount)) =>
      (true, true, claude_external_notice)
    Some(ApiKey) if !(action is (CheckMethod(_) | CheckAccount)) =>
      (
        true, false, "API key selected. Check configuration on this host before use. API credits or charges may apply.",
      )
    Some(choice) => {
      let (ok, detail) = self.check_claude_method(choice) catch {
        Refusal(_) =>
          (
            false, "Check conflicting Claude Code routes in the server environment. No request was sent.",
          )
      }
      (ok, ok && choice is Subscription, detail)
    }
  }
  {
    usage,
    account_default: self.claude_account_default(snapshot=state),
    override_method: state.override_method,
    account_profile_id: state.account_profile_id(),
    assist_profile_id: if state.scope.durable {
      usage.map(choice => state.scope.profile_id(choice))
    } else {
      None
    },
    host: host.label,
    revision: state.file.revision(binding),
    notice,
    available,
    guided,
  }
}

///|
fn claude_binding(route : Result[ClaudeBedrock, String]) -> String? {
  match route {
    Ok(value) => Some(value.binding + value.shared.to_string())
    Err(_) => None
  }
}

///|
let claude_external_notice = "Use your own Claude Code session. Run claude auth status --text in the same terminal and confirm a subscription login. Mission Control cannot verify external permissions or billing."

///|
async fn App::check_claude_method(
  self : App,
  choice : @app.ClaudeMethod,
) -> (Bool, String) raise Refusal {
  match choice {
    ExistingConnection => (false, claude_route_conflict)
    Subscription => {
      guard restricted_config(load_agents_config_from_disk(None, self.host_env)) else {
        return (
          false, "Check the trusted read-only Claude Code configuration or continue manually.",
        )
      }
      let key = self.host_env.env_vars
        .iter()
        .any(pair => {
          pair.0.to_upper() == "ANTHROPIC_API_KEY" && !pair.1.is_empty()
        })
      let warning = if key {
        "The server has an API key. A key in your terminal can take precedence over a subscription. Remove conflicting keys there first. "
      } else {
        "Resolve conflicting API keys in your terminal first. "
      }
      (true, warning + claude_external_notice)
    }
    ApiKey =>
      match
        self.restricted_assist_result(None, ActiveAgentTurn::new(), None, () => {
          ()
        }) {
        Ok(_) =>
          (
            true, "API key detected. The local check cannot verify acceptance, credit balance or charges. Check billing and spend limits in Claude Console before sending.",
          )
        Err(MissingCredential) =>
          (
            false, "Set ANTHROPIC_API_KEY in the server environment and restart the server. A subscription login cannot supply an API key.",
          )
        Err(UnsupportedEndpoint) =>
          (
            false, "Remove the Anthropic endpoint override from the server environment and restart the server.",
          )
        Err(HostPolicy) =>
          (
            false, "The server could not verify isolation. Check managed policy with your administrator or continue manually.",
          )
        Err(problem) => (false, problem.notice())
      }
  }
}
