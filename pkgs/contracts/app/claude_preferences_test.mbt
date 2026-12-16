///|
test "Claude preferences round-trip the saved choice separately from a local check" {
  let actions : Array[@app.ClaudePreferenceAction] = [
    ReadPreferences,
    CheckAccount,
    CheckMethod(ApiKey),
    CheckMethod(Subscription),
    CheckMethod(ExistingConnection),
    SaveMethod(Subscription, "last"),
    ClearMethod("last"),
    SaveDefault(ExistingConnection, "last"),
    ResetDefault("last"),
  ]
  @expect.expect(@app.claude_preferences.name()).to_equal("claude_preferences")
  for action in actions {
    let decoded : @app.ClaudePreferenceAction = @json.from_json(
      ToJson::to_json(action),
    )
    @expect.expect(decoded).to_equal(action)
  }
  for usage in [None, Some(@app.ClaudeMethod::ApiKey), Some(Subscription)] {
    let report : @app.ClaudePreferences = {
      usage,
      account_default: None,
      override_method: usage,
      account_profile_id: None,
      assist_profile_id: None,
      host: "Linux",
      revision: "last",
      notice: "Local only",
      available: false,
      guided: usage is Some(Subscription),
    }
    let decoded : @app.ClaudePreferences = @json.from_json(
      ToJson::to_json(report),
    )
    @expect.expect(decoded).to_equal(report)
  }
}

///|
test "Claude preferences reject ambiguous actions, account overrides and missing revisions" {
  for
    invalid in (
      [
        { "CheckMethod": "Automatic" },
        { "SaveMethod": { "usage": "Subscription" } },
        {
          "SaveMethod": {
            "usage": "ApiKey",
            "revision": "last",
            "account": "other",
          },
        },
        { "CheckMethod": "ApiKey", "ClearMethod": "last" },
        { "ClearMethod": null },
      ] : Array[Json]) {
    let decoded : @app.ClaudePreferenceAction? = Some(@json.from_json(invalid)) catch {
      _ => None
    }
    @expect.expect(decoded).to_equal(None)
  }
}
