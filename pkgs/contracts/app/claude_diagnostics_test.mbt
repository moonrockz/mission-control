///|
test "Diagnostics disclose only known host types and the chosen observation" {
  let hostile = @app.claude_diagnostics(
    "Linux\nPRIVATE_HOST",
    Web,
    AgentFollowup,
    TimedOut,
  )
  let copy = @app.claude_diagnostics(
    "WSL",
    Terminal,
    GuidedHandoff,
    InvalidResponse,
  )
  @expect.expect_all(s => {
    s.expect(hostile.contains("PRIVATE_HOST")).to_equal(false)
    s.expect(hostile.contains("Provider host · Unknown")).to_equal(true)
    s.expect(hostile.contains("Stage · agent_followup")).to_equal(true)
    s.expect(hostile.contains("Observed · timed_out")).to_equal(true)
    s.expect(copy.contains("Provider host · WSL")).to_equal(true)
    s.expect(copy.contains("Surface · CLI")).to_equal(true)
    s.expect(copy.contains("Stage · guided_handoff")).to_equal(true)
    s.expect(copy.contains("Observed · invalid_response")).to_equal(true)
  })
}

///|
test "Assistance notices require an exact match, without private suffixes" {
  let approved = "Claude Code reported a rate limit. Try again later. You can continue manually."
  @expect.expect_all(s => {
    s.expect(@app.safe_assist_failure(approved)).to_equal(Some(approved))
    for
      value in [approved + "\nPRIVATE", "PRIVATE " + approved, "credential", ""] {
      s.expect(@app.safe_assist_failure(value)).to_equal(None)
    }
  })
}
