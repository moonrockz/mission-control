///|
/// Configuration is the only place that checks or changes the usage method.
async fn config_claude(
  host : Host,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  try {
    let server = command.server()
    host.claude_preferences(server)
    command.writer.done(ExitCode::success())
  } catch {
    failure => command.launch_failure(failure)
  }
}

///|
async fn Host::preference_answer(
  self : Host,
  prompt : String,
) -> String raise LaunchFailure {
  (self.write)(Stdout(prompt))
  guard self.read_stdin_line is Some(read) else { return "" }
  match (read() catch { _ => raise Refused("Could not read the choice.") }) {
    Some(Line(line)) => line.trim().to_owned().to_lower()
    Some(Oversized) => raise Refused("Choose one listed option.")
    None => ""
  }
}

///|
async fn Host::edit_connection(
  self : Host,
  server : ServerInfo,
  saved : @app.ClaudePreferences,
  assistance_only~ : Bool,
) -> @app.ClaudePreferences raise LaunchFailure {
  let impact = if assistance_only {
    "Setup and issue assistance only. Agents and Studio are unchanged."
  } else if saved.override_method is None {
    "New Agents, Studio and assistance requests on this host."
  } else {
    "New Agents and Studio requests only. Assistance keeps its override."
  }
  (self.write)(Stdout(impact))
  let selection = self.preference_answer(
    "1. Subscription · Use your own Claude Code session. External billing is unverified.\n2. API key · Send reviewed requests from Mission Control. API credits or charges may apply.\n3. Use existing Claude Code connection\nChoose a method or press Enter to cancel.",
  )
  let choice : @app.ClaudeMethod = match selection {
    "1" | "subscription" => Subscription
    "2" | "api key" => ApiKey
    "3" | "use existing claude code connection" => ExistingConnection
    _ => return saved
  }
  let before = if assistance_only {
    saved.override_method
  } else {
    saved.account_default
  }
  if before == Some(choice) &&
    !(choice is ExistingConnection && !saved.available) {
    (self.write)(Stdout("This connection is already saved."))
    return saved
  }
  (self.write)(
    Stdout(
      match choice {
        ApiKey => api_usage
        Subscription => external_usage
        ExistingConnection => existing_usage
      },
    ),
  )
  let prompt = (if assistance_only {
      "Save assistance override · "
    } else {
      "Save account default · "
    }) +
    usage_label(choice) +
    "? Type save to confirm or press Enter to cancel."
  if self.preference_answer(prompt) == "save" {
    let updated = self.call(
      server,
      @app.claude_preferences,
      if assistance_only {
        SaveMethod(choice, saved.revision)
      } else {
        SaveDefault(choice, saved.revision)
      },
    )
    let after = if assistance_only {
      updated.override_method
    } else {
      updated.account_default
    }
    guard after == Some(choice) && updated.host == saved.host else {
      raise Refused(
        "Could not confirm the saved connection. Reopen Claude Code Preferences.",
      )
    }
    (self.write)(Stdout("Saved. Review sources again before sending."))
    return updated
  }
  saved
}

///|
async fn Host::check_connection(
  self : Host,
  server : ServerInfo,
  saved : @app.ClaudePreferences,
  assistance_only~ : Bool,
) -> Unit raise LaunchFailure {
  let usage = if assistance_only || saved.override_method is None {
    saved.usage
  } else {
    saved.account_default
  }
  guard usage is Some(choice) else {
    (self.write)(
      Stdout(
        "No connection to check. Review the account default or assistance override.",
      ),
    )
    return
  }
  let check : @app.ClaudePreferenceAction = if !assistance_only &&
    saved.override_method is Some(_) {
    CheckAccount
  } else {
    CheckMethod(choice)
  }
  let report = self.call(server, @app.claude_preferences, check)
  guard report.usage == saved.usage &&
    report.account_profile_id == saved.account_profile_id &&
    report.assist_profile_id == saved.assist_profile_id &&
    report.revision == saved.revision &&
    report.host == saved.host else {
    raise Refused("Configuration changed. Reopen Claude Code Preferences.")
  }
  let subject = if assistance_only {
    "Assistance connection"
  } else {
    "Account default"
  }
  (self.write)(
    Stdout(
      subject +
      " · Check for assistance · " +
      usage_label(choice) +
      " · " +
      issue_terminal(report.notice),
    ),
  )
  (self.write)(Stdout("Checked locally. No request sent."))
}

///|
async fn Host::claude_preferences(
  self : Host,
  server : ServerInfo,
) -> Unit raise LaunchFailure {
  let mut saved = self.call(server, @app.claude_preferences, ReadPreferences)
  while true {
    let current = saved.account_default
      .map(usage_label)
      .unwrap_or("Inherit trusted Claude Code")
    let assistance = saved.override_method
      .map(usage_label)
      .unwrap_or("Use account default")
    let effective = saved.usage.map(usage_label).unwrap_or("Continue manually")
    (self.write)(
      Stdout(
        "Claude Code Preferences · My account · " + issue_terminal(saved.host),
      ),
    )
    (self.write)(
      Stdout(
        "Account default · " +
        current +
        "\nAssistance override · " +
        assistance +
        "\nUsed by\nAgents and Studio · " +
        current +
        " · Account default" +
        "\nAI assistance · Setup and issue workflows · " +
        effective +
        (if saved.override_method is None {
          " · Account default"
        } else {
          " · Override"
        }) +
        "\nConnection status · " +
        issue_terminal(saved.notice),
      ),
    )
    let override_label = if saved.override_method is None {
      "Use a different connection for assistance"
    } else {
      "Edit override"
    }
    let answer = self.preference_answer(
      "1. Change default\n2. Check configuration (local only)\n3. Diagnostic details\n4. Reset account default\n5. Review diagnostics\n6. " +
      override_label +
      "\n7. Use account default for assistance\n8. Check assistance configuration\nChoose a number or press Enter to finish.",
    )
    match answer {
      "" => return
      "1" | "6" =>
        saved = self.edit_connection(
          server,
          saved,
          assistance_only=answer == "6",
        )
      "2" | "8" =>
        self.check_connection(server, saved, assistance_only=answer == "8")
      "3" => {
        for configured in [saved.account_default, saved.override_method] {
          match configured {
            Some(ExistingConnection) => (self.write)(Stdout(existing_usage))
            Some(Subscription) => (self.write)(Stdout(external_usage))
            Some(ApiKey) => (self.write)(Stdout(api_usage))
            None => ()
          }
        }
        (self.write)(Stdout(usage_details))
      }
      "4" =>
        if saved.account_default is Some(_) &&
          self.preference_answer(
            "Restore the trusted Claude Code default for new requests? [yes/No]",
          ) ==
          "yes" {
          saved = self.call(
            server,
            @app.claude_preferences,
            ResetDefault(saved.revision),
          )
        }
      "5" => self.review_diagnostics(saved.host)
      "7" =>
        if saved.override_method is Some(_) &&
          self.preference_answer(
            "Remove the override for setup and issue assistance? [yes/No]",
          ) ==
          "yes" {
          saved = self.call(
            server,
            @app.claude_preferences,
            ClearMethod(saved.revision),
          )
          (self.write)(Stdout("Assistance now follows your account default."))
        }
      _ => (self.write)(Stdout("Choose a listed number."))
    }
  }
}

///|
/// Collect two menu choices. No provider text, paths or typed explanations
/// are included, and the CLI never copies or sends the result.
async fn Host::review_diagnostics(
  self : Host,
  platform : String,
) -> Unit raise LaunchFailure {
  while true {
    let stage : @app.ClaudeStage = match
      self.preference_answer(
        "Review diagnostics · Where did it fail?\n1. Check configuration\n2. Agents first turn\n3. Agents follow-up\n4. Assist setup\n5. Issue assistance\n6. Guided handoff\nChoose a number or press Enter to discard.",
      ) {
      "1" => Configuration
      "2" => AgentFirstTurn
      "3" => AgentFollowup
      "4" => AssistSetup
      "5" => IssueAssistance
      "6" => GuidedHandoff
      _ => return
    }
    let reason : @app.ClaudeReason = match
      self.preference_answer(
        "What did you observe?\n1. Unavailable\n2. Refused\n3. Cancelled\n4. Timed out\n5. Invalid response\n6. Other\nChoose a number or press Enter to discard.",
      ) {
      "1" => Unavailable
      "2" => Refused
      "3" => Cancelled
      "4" => TimedOut
      "5" => InvalidResponse
      "6" => Other
      _ => return
    }
    (self.write)(
      Stdout(@app.claude_diagnostics(platform, Terminal, stage, reason)),
    )
    if self.preference_answer(
        "Review before copying manually. Nothing was sent. Type edit to change the summary or press Enter to discard.",
      ) !=
      "edit" {
      return
    }
  }
}
