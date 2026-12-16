///|
test "Only an explicit visit to the fixed GitHub device page leaves the window" {
  let page = "https://github.com/login/device"
  assert_eq(@desktop.github_device_page(page, user_gesture=true), Some(page))
  assert_eq(@desktop.github_device_page(page, user_gesture=false), None)
  for
    url in [
      page + "?code=DEMO-TEST",
      page + "#fragment",
      page + "/",
      "https://github.com.example/login/device",
      "http://github.com/login/device",
      "https://github.com/login",
      "file:///login/device",
    ] {
    assert_eq(@desktop.github_device_page(url, user_gesture=true), None)
  }
}
