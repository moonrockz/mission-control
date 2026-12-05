///|
test "ReconnectDraft handles single-digit typing, auto-advance, and backspace" {
  let d0 = @reconnect.ReconnectDraft::empty()
  assert_eq(d0.formatted_code(), None)
  let (d1, focus1) = d0.with_digit_input(0, "4")
  assert_eq(d1.digits()[0], "4")
  assert_eq(focus1, Some(1))
  let (d2, focus2) = d1.with_digit_input(1, "8")
  assert_eq(d2.digits()[1], "8")
  assert_eq(focus2, Some(2))
  let (d3, focus3) = d2.with_backspace(2)
  assert_eq(d3.digits()[1], "")
  assert_eq(focus3, Some(1))
  let (d4, focus4) = d3.with_backspace(0)
  assert_eq(d4.digits()[0], "")
  assert_eq(focus4, Some(0))
}

///|
test "ReconnectDraft distributes pasted formatted codes across all 8 boxes" {
  let d0 = @reconnect.ReconnectDraft::empty()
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
test "ReconnectDraft switches to RawToken and rejects phishing URLs" {
  let d0 = @reconnect.ReconnectDraft::empty()
  let link = "http://127.0.0.1:3090/?access_token=abc123XYZ_-"
  let (d1, _) = d0.with_digit_input(0, link)
  assert_eq(d1.mode(), RawToken)
  assert_eq(
    d1.submission("http://127.0.0.1:3090"),
    Some(RedeemOnOrigin("abc123XYZ_-")),
  )
  let expected_url = match @reconnect.LocalLaunchUrl::parse(link) {
    Some(url) => url
    None => fail("expected valid local launch URL")
  }
  assert_eq(
    d1.submission("http://127.0.0.1:60000"),
    Some(NavigateToLocalUrl(expected_url)),
  )
  for
    bad in [
      "http://127.0.0.1:3090@evil.example/?access_token=secret", "http://localhost:80@evil.example/?access_token=secret",
      "https://127.0.0.1:3090/?access_token=secret", "http://127.0.0.1:0/?access_token=secret",
      "http://127.0.0.1:99999/?access_token=secret", "http://example.com:3090/?access_token=secret",
    ] {
    assert_eq(@reconnect.LocalLaunchUrl::parse(bad), None)
  }
}

///|
test "token_command and reconnect_dialog_view work cleanly" {
  let stable = @app.InstanceName("stable")
  let preview = @app.InstanceName("preview")
  assert_eq(@reconnect.token_command(stable), "mission-control token")
  assert_eq(
    @reconnect.token_command(preview),
    "mission-control token --instance preview",
  )
  let _ = @reconnect.reconnect_dialog_view(
    dialog_id="reconnect-dialog",
    Some(@reconnect.ReconnectDraft::empty()),
    instance=stable,
    origin="http://127.0.0.1:3090",
    on_digit_typed=(_, _) => @cmd.none,
    on_digit_backspace=_ => @cmd.none,
    on_digit_focused=_ => @cmd.none,
    on_raw_typed=_ => @cmd.none,
    on_mode_chosen=_ => @cmd.none,
    on_submit=@cmd.none,
    on_cancel=@cmd.none,
    on_close=@cmd.none,
  )
}
