///|
test "the native provider has only a fixed Windows entry and no Unix settings" {
  assert_eq(native_provider_environment(Windows), {
    "MISSION_CONTROL_SOURCE_PROVIDER_FORMAT": "1",
  })
  assert_true(native_provider_environment(MacOs).is_empty())
  assert_true(native_provider_environment(Linux).is_empty())
}
