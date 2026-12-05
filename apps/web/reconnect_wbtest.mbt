///|
test "ReconnectDraft handles single-digit typing, auto-advance, and backspace" {
  let d0 = ReconnectDraft::empty()
  assert_eq(d0.formatted_code(), None)
  let (d1, focus1) = d0.with_digit_input(0, "4")
  assert_eq(d1.digits()[0], "4")
  assert_eq(focus1, Some(1))
  let (d2, focus2) = d1.with_digit_input(1, "8")
  assert_eq(d2.digits()[1], "8")
  assert_eq(focus2, Some(2))
  // Backspace on empty box 2 clears box 1 and steps back.
  let (d3, focus3) = d2.with_backspace(2)
  assert_eq(d3.digits()[1], "")
  assert_eq(focus3, Some(1))
  // Backspace on filled box 0 clears box 0 in place.
  let (d4, focus4) = d3.with_backspace(0)
  assert_eq(d4.digits()[0], "")
  assert_eq(focus4, Some(0))
}

///|
test "ReconnectDraft distributes pasted formatted codes across all 8 boxes" {
  let d0 = ReconnectDraft::empty()
  let (d1, focus) = d0.with_digit_input(0, "4829-1037")
  assert_eq(d1.mode(), CodeBoxes)
  assert_eq(d1.formatted_code(), Some("4829-1037"))
  assert_eq(focus, Some(7))
  assert_eq(
    d1.submission("http://127.0.0.1:3090"),
    Some(RedeemOnOrigin("4829-1037")),
  )
}

///|
test "ReconnectDraft switches to RawToken when a launch link or bearer token is pasted" {
  let d0 = ReconnectDraft::empty()
  let link = "http://127.0.0.1:3090/?access_token=abc123XYZ_-"
  let (d1, _) = d0.with_digit_input(0, link)
  assert_eq(d1.mode(), RawToken)
  // Same-origin link extracts the access_token to preserve the current hash.
  assert_eq(
    d1.submission("http://127.0.0.1:3090"),
    Some(RedeemOnOrigin("abc123XYZ_-")),
  )
  // Different localhost port navigates directly to the new server URL.
  let expected_url = match LocalLaunchUrl::parse(link) {
    Some(url) => url
    None => fail("expected valid local launch URL")
  }
  assert_eq(
    d1.submission("http://127.0.0.1:60000"),
    Some(NavigateToLocalUrl(expected_url)),
  )
}

///|
test "LocalLaunchUrl rejects userinfo phishing URLs and non-loopback hosts" {
  for
    bad in [
      "http://127.0.0.1:3090@evil.example/?access_token=secret", "http://localhost:80@evil.example/?access_token=secret",
      "http://127.0.0.1@evil.example/", "https://127.0.0.1:3090/?access_token=secret",
      "http://127.0.0.1:0/?access_token=secret", "http://127.0.0.1:99999/?access_token=secret",
      "http://127.0.0.1/?access_token=secret", "http://example.com:3090/?access_token=secret",
      "http://127.0.0.1:3090/path with spaces",
    ] {
    assert_eq(LocalLaunchUrl::parse(bad), None)
    let draft = ReconnectDraft::empty().with_mode(RawToken).with_raw_token(bad)
    assert_false(
      draft.submission("http://127.0.0.1:60000") is Some(NavigateToLocalUrl(_)),
    )
  }
  assert_true(
    LocalLaunchUrl::parse("http://localhost:3090/?access_token=ok") is Some(_),
  )
}

///|
test "token_command includes --instance only for non-stable instances" {
  let stable = @app.InstanceName("stable")
  let preview = @app.InstanceName("preview")
  assert_eq(token_command(stable), "mission-control token")
  assert_eq(token_command(preview), "mission-control token --instance preview")
}

///|
test "ReconnectDialog opens and submits from both Reconnecting and Restarted states" {
  let base = Model(
    surface=Browser,
    instance=@app.InstanceName("stable"),
    origin="http://127.0.0.1:3090",
    primary_sidebar=Shown,
    window=Wide,
  )
  // From Reconnecting: opens dialog and focuses first digit box.
  let (reconnecting, _) = step(base, ConnectionChanged(Reconnecting))
  let (opened, effects) = step(reconnecting, ReconnectOpened)
  assert_true(opened.dialog is ReconnectDialog(_))
  assert_eq(effects, [
    ShowDialog(ReconnectElement),
    FocusElementId("reconnect-digit-0"),
  ])
  // Transitioning to Restarted while typing keeps the dialog open.
  let (restarted_open, _) = step(opened, ConnectionChanged(Restarted))
  assert_true(restarted_open.dialog is ReconnectDialog(_))
  // Typing/pasting a full code and submitting works even after Restarted.
  let (filled, _) = step(restarted_open, ReconnectDigitTyped(0, "4829-1037"))
  let (submitting, submit_effects) = step(filled, ReconnectSubmitted)
  match submitting.dialog {
    ReconnectDialog(draft) => assert_eq(draft.state(), Submitting)
    _ => fail("expected ReconnectDialog in Submitting state")
  }
  assert_eq(submit_effects, [RedeemReconnect(RedeemOnOrigin("4829-1037"))])
  // Also opens fresh from Restarted state (e.g. clicking "Enter access code" or "Not connected").
  let (restarted, _) = step(base, ConnectionChanged(Restarted))
  let (reopened, reopen_effects) = step(restarted, ReconnectOpened)
  assert_true(reopened.dialog is ReconnectDialog(_))
  assert_eq(reopen_effects, [
    ShowDialog(ReconnectElement),
    FocusElementId("reconnect-digit-0"),
  ])
}
