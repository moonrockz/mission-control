///|
test "each instance has its own application identifier" {
  let cases = [
    ("stable", "dev.moonrockz.mission-control.stable"),
    ("dev", "dev.moonrockz.mission-control.dev"),
    ("review-42", "dev.moonrockz.mission-control.review-42"),
  ]
  for case in cases {
    let (instance, identifier) = case
    assert_eq(@desktop.app_identifier(name(instance)), identifier)
  }
}

///|
test "the title names each instance that is not stable" {
  let stable = @app.InstanceName::of_channel(@contracts.Channel::Stable)
  let preview = @app.InstanceName::of_channel(@contracts.Channel::Preview)
  let dev = @app.InstanceName::of_channel(@contracts.Channel::Dev)
  assert_eq(@desktop.window_title(stable), "Mission Control")
  assert_eq(@desktop.window_title(preview), "Mission Control (preview)")
  assert_eq(@desktop.window_title(dev), "Mission Control (dev)")
  assert_eq(@desktop.window_title(name("nightly")), "Mission Control (nightly)")
}
